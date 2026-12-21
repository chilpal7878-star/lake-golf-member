#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""회원관리 앱 Supabase RPC E2E 테스트 (gm_* RPC).

실행:
  python3 supabase/test_e2e.py
  (SUPABASE_ACCESS_TOKEN 이 환경에 있으면 테스트가 만든 행을 SQL 로 정리합니다.)

 · anon 키는 app-core.js 에서 읽습니다 (공개용 키 — 비밀 아님).
 · 테스트가 만든 회원·매출·출석·락커배정은 끝나면 모두 지웁니다(기준 시드: 상품·가격·락커 228칸·강사·설정은 유지).
"""
import json, os, re, sys, urllib.request, urllib.error, datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE = open(os.path.join(ROOT, 'app-core.js'), encoding='utf-8').read()
URL = re.search(r"var SUPABASE_URL = global\.SUPABASE_URL \|\| '([^']+)'", CORE).group(1)
ANON = re.search(r"var SUPABASE_ANON_KEY = global\.SUPABASE_ANON_KEY \|\| '([^']+)'", CORE).group(1)
PROJECT = re.search(r'project/([a-z]+)/editor', CORE).group(1)
MGMT = 'https://api.supabase.com/v1'
TOKEN = os.environ.get('SUPABASE_ACCESS_TOKEN', '').strip()

PASS = 0
FAIL = 0
FAILS = []


def ok(name, cond, detail=''):
    global PASS, FAIL
    if cond:
        PASS += 1
    else:
        FAIL += 1
        FAILS.append((name, str(detail)[:300]))
        print('  FAIL', name, '|', str(detail)[:300])


def eq(name, actual, expected):
    ok(name, actual == expected, 'expected=%r actual=%r' % (expected, actual))


def rpc(name, args, raw=False):
    req = urllib.request.Request(URL + '/rest/v1/rpc/' + name, data=json.dumps(args or {}).encode(),
                                 method='POST', headers={'apikey': ANON, 'Authorization': 'Bearer ' + ANON,
                                                         'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            body = r.read().decode('utf-8')
            return (r.status, body) if raw else json.loads(body) if body else None
    except urllib.error.HTTPError as e:
        body = e.read().decode('utf-8', 'replace')
        if raw:
            return e.code, body
        try:
            return json.loads(body)
        except Exception:
            return {'ok': False, 'message': 'HTTP %s %s' % (e.code, body[:200])}


def rest_get(path):
    req = urllib.request.Request(URL + '/rest/v1/' + path, headers={'apikey': ANON, 'Authorization': 'Bearer ' + ANON})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read().decode('utf-8')
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode('utf-8', 'replace')


def sql(query):
    if not TOKEN:
        return None
    req = urllib.request.Request(MGMT + '/projects/%s/database/query' % PROJECT,
                                 data=json.dumps({'query': query}).encode(), method='POST',
                                 headers={'Authorization': 'Bearer ' + TOKEN, 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read().decode('utf-8') or 'null')
    except urllib.error.HTTPError as e:
        print('SQL ERROR', e.read().decode('utf-8', 'replace')[:300])
        return None


PIN = '1004'
DRY = '--dry' in sys.argv

# 오늘 날짜 (DB 시간대와 같도록 gm_get_admin_data 의 today 사용)
base0 = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
assert isinstance(base0, dict) and base0.get('ok'), base0
TODAY = base0['today']
D = datetime.date.fromisoformat(TODAY)


def ds(n):
    return (D + datetime.timedelta(days=n)).isoformat()


def dot(s):
    return '%s.%s.%s' % (s[:4], s[5:7], s[8:10])


def dot_range(a, b):
    return dot(a) + '~' + dot(b)


# ───────────────────────────────────────────────────────────────────────────
print('== 1. 분리·권한 ==')
st, body = rest_get('gm_members?select=id')
ok('gm_members 직접 SELECT 차단(빈 배열 또는 거부)', st >= 400 or body.strip() in ('[]', ''), '%s %s' % (st, body[:120]))
st, body = rpc('gm_settings_json', {}, raw=True)
ok('helper gm_settings_json 은 anon 실행 불가', st >= 400, '%s %s' % (st, body[:120]))
st, body = rpc('gm_member_view_json', {'p_m': None, 'p_today': None}, raw=True)
ok('helper gm_member_view_json 은 anon 실행 불가', st >= 400, '%s %s' % (st, body[:120]))
eq('gm_check_pin(1004)', rpc('gm_check_pin', {'p_pin': PIN}), True)
eq('gm_check_pin(0000)', rpc('gm_check_pin', {'p_pin': '0000'}), False)
bad = rpc('gm_get_admin_data', {'p_pin': '0000', 'p_month': ''})
ok('get_admin_data 잘못된 PIN 거부', bad.get('ok') is False, bad)
bad = rpc('gm_save_settings', {'p_pin': '0000', 'p_patch': {'아카데미명': 'x'}})
ok('save_settings 잘못된 PIN 거부', bad.get('ok') is False, bad)

if TOKEN:
    fks = sql("select count(*) as n from pg_constraint c join pg_class t on t.oid=c.conrelid "
              "where c.contype='f' and t.relname like 'gm_%'")
    eq('gm_* 테이블에 외래키 없음', fks[0]['n'] if fks else None, 0)
    refs = sql("select count(*) as n from pg_proc p join pg_namespace n on n.oid=p.pronamespace "
               "where n.nspname='public' and p.proname like 'gm_%' and "
               "(p.prosrc ~ '(from|join|into|update|table)\\s+(public\\.)?(pros|bookings|cancellations|blocked_slots|holidays)\\M')")
    eq('gm_* 함수가 레슨 테이블을 참조하지 않음', refs[0]['n'] if refs else None, 0)
    lc = sql("select (select count(*) from pros) pros, (select count(*) from holidays) holidays, "
             "(select count(*) from bookings) bookings")
    it = sql("select table_name from information_schema.tables where table_schema='public' and table_name in "
             "('pros','bookings','cancellations','blocked_slots','holidays') order by table_name")
    eq('레슨 테이블 5개 그대로', [r['table_name'] for r in (it or [])],
       ['blocked_slots', 'bookings', 'cancellations', 'holidays', 'pros'])

print('== 2. 기준 시드(초기화 상태) ==')
eq('상품 4종', len(base0['products']), 4)
eq('가격행 22개', len(base0['prices']), 22)
eq('락커 228칸', len(base0['lockers']), 228)
eq('담당강사 4명', base0['teachers'], ['최서인프로', '이원프로', '이운희프로', '전설의인물'])
eq('락커 상단 103칸', sum(1 for l in base0['lockers'] if l['floor'] == '상단'), 103)
eq('락커 하단 125칸', sum(1 for l in base0['lockers'] if l['floor'] == '하단'), 125)
eq('설정 아카데미명', base0['settings'].get('아카데미명'), '레이크프리미엄골프아카데미')
ok('설정에 관리자비밀번호 비노출', '관리자비밀번호' not in base0['settings'])
# 초기화 상태 확인은 별도(reset_members.sql 후 확인). 여기서는 시드가 있는지만 봅니다.

exp = rpc('gm_export_all', {'p_pin': PIN})
ok('export_all ok', exp.get('ok') is True and all(k in exp for k in ('members', 'memberships', 'attendance', 'sales', 'lockers', 'products', 'prices')), exp.keys())

print('== 3. 신규 회원 등록(결합상품 + 락커) ==')
tel = '010-9999-7788'
reg = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {
    'name': '테스트회원', 'phone': tel, 'gender': '여', 'teacher': '이원프로', 'group': '키즈',
    'items': [{'priceId': 'PR010'}], 'startDate': TODAY,
    'paymentMethod': '카드', 'discount': '0', 'payTeacher': '이원프로',
    'lockerNo': '1', 'lockerMonths': '2', 'lockerPin': '4321', 'lockerMemo': '테스트락커',
    'splitCombo': True, 'memo': '자동테스트'}})
ok('registerMember ok', reg.get('ok') is True, reg)
TM = reg.get('memberId')
ok('memberId 발급', bool(TM), reg)
eq('memberNo = 연락처 뒤 4자리(7788)', reg.get('memberNo'), '7788')
MS_MAIN = reg.get('membershipId')
MS_LESSON = reg.get('lessonMembershipId')
ok('수강권 2줄(본 + 분리 레슨권) 생성', bool(MS_MAIN) and bool(MS_LESSON) and MS_MAIN != MS_LESSON, reg)
eq('등록 항목 3개(수강+레슨+락커)', len(reg.get('items') or []), 3)
eq('결제 합계 790000 + 락커 1번(상단 10000×2) = 810000', reg.get('total'), 810000)

d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
m = next((x for x in d['members'] if x['id'] == TM), None)
ok('신규 회원 저장됨', m is not None and m['name'] == '테스트회원' and m['gender'] == '여' and m['group_name'] == '키즈' and m['teacher'] == '이원프로', m)
mss = [x for x in d['memberships'] if x['member_id'] == TM]
eq('테스트 회원 수강권 2건', len(mss), 2)
main = next((x for x in mss if x['id'] == MS_MAIN), None)
les = next((x for x in mss if x['id'] == MS_LESSON), None)
ok('본 수강권: 종일 이용권 4개월+레슨22회 · 총0/잔여0 · 기간제(N)', main and main['name'] == '종일 이용권 4개월+레슨22회' and main['total_count'] == 0 and main['remain_count'] == 0 and main['count_based'] == 'N' and main['price_id'] == 'PR010', main)
ok('본 수강권 종료일 = 시작+4×30-1', main and main['end_date'] == ds(119), main)
ok('분리 레슨권: 레슨권 22회 · 총22/잔여22 · 횟수제(Y) · 금액 0', les and les['name'] == '레슨권 22회' and les['total_count'] == 22 and les['remain_count'] == 22 and les['count_based'] == 'Y' and float(les['amount']) == 0 and '결합상품 분리' in les['memo'], les)
la = next((x for x in d['locker_assign'] if x['locker_no'] == 1 and x['status'] == '사용'), None)
ok('락커 1번 배정(2개월 · 종료일 +59일 · 비번 4321)', la and la['member_id'] == TM and la['end_date'] == ds(59) and la['pin'] == '4321' and la['memo'] == '테스트락커', la)
sales = [x for x in d['sales_all_top'] if x['member_id'] == TM]
eq('매출 3줄(본 790000 카드 · 레슨 0원 · 락커 20000)', sorted((x['kind'], float(x['amount']), x['method']) for x in sales),
   sorted([('신규', 790000.0, '카드'), ('레슨', 0.0, '카드'), ('락커', 20000.0, '카드')]))
ok('락커 매출 메모 = "1번 락커"', any(x['kind'] == '락커' and x['memo'] == '1번 락커' for x in sales))
ok('본 매출 카드금액=790000', any(x['kind'] == '신규' and float(x['card_amount']) == 790000 and float(x['cash_amount']) == 0 for x in sales))

print('== 3b. 회원번호 직접 입력·중복 방지 (v10.26) ==')
# (1) 회원번호를 직접 넣어 등록
regn1 = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {
    'name': '번호테스트1', 'memberNo': '3311', 'phone': '010-3333-1111',
    'items': [{'priceId': 'PR018'}], 'startDate': TODAY, 'paymentMethod': '카드', 'splitCombo': False}})
ok('회원번호 직접 입력(3311)으로 신규 등록 ok', regn1.get('ok') is True and regn1.get('memberNo') == '3311', regn1)
TMN1 = regn1.get('memberId')
# (2) 이미 쓰는 회원번호는 거부 (앞뒤 공백도 정리 후 비교)
for label, mn in (('같은 번호', '3311'), ('공백 포함', '  3311  ')):
    bad = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {
        'name': '번호테스트2', 'memberNo': mn, 'phone': '010-3333-1111',
        'items': [{'priceId': 'PR018'}], 'startDate': TODAY, 'paymentMethod': '카드', 'splitCombo': False}})
    ok('이미 사용 중인 회원번호 등록 거부 — ' + label, bad.get('ok') is False and '이미 사용 중인 회원번호(3311)' in (bad.get('message') or ''), bad)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
ok('중복 거부 시 회원이 새로 생기지 않음', sum(1 for x in d['members'] if x['name'] == '번호테스트2') == 0)
# (3) 만료회원 회원번호를 휴대폰 전체번호로 변경 → 4자리 번호가 비워짐
r = rpc('gm_update_member', {'p_pin': PIN, 'p_id': TMN1, 'p_patch': {'memberNo': '010-3333-1111'}})
ok('회원정보수정: 회원번호를 휴대폰 전체번호로 변경 ok', r.get('ok') is True and r.get('member', {}).get('no') == '010-3333-1111', r)
# (4) 이제 같은 4자리(3311)로 신규 등록 ok
regn2 = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {
    'name': '번호테스트2', 'memberNo': '3311', 'phone': '010-3333-1111',
    'items': [{'priceId': 'PR018'}], 'startDate': TODAY, 'paymentMethod': '카드', 'splitCombo': False}})
ok('비워진 회원번호(3311)로 신규 등록 ok', regn2.get('ok') is True and regn2.get('memberNo') == '3311', regn2)
TMN2 = regn2.get('memberId')
# (5) 다른 회원이 쓰는 번호로는 수정 거부, 자기 번호 그대로 저장은 ok
bad = rpc('gm_update_member', {'p_pin': PIN, 'p_id': TMN2, 'p_patch': {'memberNo': '010-3333-1111'}})
ok('회원번호 수정: 다른 회원이 쓰는 번호면 거부', bad.get('ok') is False and '이미 사용 중인 회원번호(010-3333-1111)' in (bad.get('message') or ''), bad)
r = rpc('gm_update_member', {'p_pin': PIN, 'p_id': TMN1, 'p_patch': {'memberNo': '010-3333-1111'}})
ok('회원번호 수정: 자기 번호 그대로 저장 ok', r.get('ok') is True and r.get('member', {}).get('no') == '010-3333-1111', r)
# (6) 회원번호를 비우면 기존처럼 연락처 뒤 4자리 자동 생성(3311 사용 중 → 더 긴 숫자로 회피)
regn3 = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {
    'name': '번호테스트3', 'phone': '010-4444-3311',
    'items': [{'priceId': 'PR018'}], 'startDate': TODAY, 'paymentMethod': '카드', 'splitCombo': False}})
ok('회원번호 생략 시 자동 생성(뒤 4자리 3311 사용 중 → 43311)', regn3.get('ok') is True and regn3.get('memberNo') == '43311', regn3)
TMN3 = regn3.get('memberId')

print('== 4. 회원 통합결제(addMembership) ==')
r = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM, 'p_payload': {
    'items': [{'type': 'ms', 'priceId': 'PR005', 'startDate': TODAY}],
    'paymentMethod': '카드+현금', 'cardAmount': '120000', 'cashAmount': '100000', 'discount': '0',
    'payTeacher': '이원프로', 'splitCombo': False, 'memo': '분할결제'}})
ok('addMembership 카드+현금 ok', r.get('ok') is True and r.get('method') == '카드+현금' and r.get('cardAmount') == 120000 and r.get('cashAmount') == 100000 and r.get('unpaid') == 0, r)
MS_FIX = r.get('membershipId')
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
s = next((x for x in d['sales_all_top'] if x['id'] == (r.get('membership') or {}).get('__row')), None)
ok('분할 매출 저장(카드 120000 / 현금 100000)', any(x['member_id'] == TM and x['memo'] == '분할결제' and float(x['card_amount']) == 120000 and float(x['cash_amount']) == 100000 and float(x['amount']) == 220000 for x in d['sales_all_top']), [x for x in d['sales_all_top'] if x['memo'] == '분할결제'])
ok('재등록 구분(기존 수강권 있는 회원)', any(x['member_id'] == TM and x['memo'] == '분할결제' and x['kind'] == '재등록' for x in d['sales_all_top']))

# 할인 + 미납
r = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM, 'p_payload': {
    'items': [{'type': 'ms', 'priceId': 'PR014'}], 'startDate': TODAY,
    'paymentMethod': '미납', 'discount': '30000', 'splitCombo': False, 'memo': '할인미납'}})
ok('addMembership 할인+미납 ok', r.get('ok') is True and r.get('total') == 170000 and r.get('unpaid') == 170000 and r.get('discount') == 30000, r)
MS_UNPAID = r.get('membershipId')
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_UNPAID})
ok('미납 수강권 상태 = 미납', nh.get('ok') and nh['membership']['status'] == '미납', nh.get('membership'))
# 잘못된 금액
bad = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM, 'p_payload': {
    'items': [{'type': 'ms', 'priceId': 'PR014'}], 'paymentMethod': '카드+현금', 'cardAmount': '100000', 'cashAmount': '200000', 'splitCombo': False}})
ok('카드+현금 합계 초과 거부', bad.get('ok') is False and '보다 큽니다' in bad.get('message', ''), bad)
bad = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM, 'p_payload': {
    'items': [{'type': 'ms', 'priceId': 'PR014'}], 'paymentMethod': '카드', 'discount': '9999999', 'splitCombo': False}})
ok('할인 > 결제금액 거부', bad.get('ok') is False and '할인액' in bad.get('message', ''), bad)

# 미납 수납
r = rpc('gm_settle_unpaid', {'p_pin': PIN, 'p_id': MS_UNPAID, 'p_method': '현금'})
ok('settleUnpaid ok', r.get('ok') is True and r.get('membership', {}).get('unpaid') == 0, r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_UNPAID})
ok('수납 후 상태 유효', nh['membership']['status'] == '유효', nh['membership']['status'])
r2 = rpc('gm_settle_unpaid', {'p_pin': PIN, 'p_id': MS_UNPAID, 'p_method': '현금'})
ok('미납 없으면 수납 거부', r2.get('ok') is False and '미납 금액이 없습니다' in r2.get('message', ''), r2)

print('== 5. 결제 상세 수정(updatePaymentDetail) ==')
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
sale_main = next(x for x in d['sales_all_top'] if x['member_id'] == TM and x['kind'] == '신규' and float(x['amount']) == 790000)
row_main = sale_main['id']
# (a) 검증 실패들
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_main), 'p_patch': {'amount': 800000, 'cardAmount': 790000, 'cashAmount': 0, 'unpaid': 0}})
ok('합계 불일치 거부', bad.get('ok') is False and '다릅니다' in bad.get('message', ''), bad)
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_main), 'p_patch': {'date': '2026-13-40'}})
ok('잘못된 결제일 거부', bad.get('ok') is False and '결제일' in bad.get('message', ''), bad)
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_main), 'p_patch': {'startDate': ds(10), 'endDate': ds(5)}})
ok('종료일<시작일 거부', bad.get('ok') is False and '빠릅니다' in bad.get('message', ''), bad)
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_main), 'p_patch': {'total': 5}})
ok('기간제 수강권 횟수 수정 거부', bad.get('ok') is False and '기간제' in bad.get('message', ''), bad)
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_main), 'p_patch': {'date': ds(3)}})
ok('이후 결제일은 오늘로 맞춤(ok, date=today)', bad.get('ok') is True and bad['sale']['date'] == TODAY, bad)
# 되돌리기: 오늘 그대로
# (b) 금액·할인·강사·메모 + 기간 수정 (본 수강권)
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_main), 'p_patch': {
    'date': TODAY, 'method': '카드+현금', 'amount': 770000, 'discount': 20000,
    'cardAmount': 700000, 'cashAmount': 70000, 'unpaid': 0,
    'teacher': '최서인프로', 'memo': '수정됨',
    'startDate': ds(-10), 'endDate': ds(109)}})
ok('updatePaymentDetail 본 수강권 수정 ok', r.get('ok') is True and r['sale']['amount'] == 770000 and r['sale']['discount'] == 20000 and r['sale']['method'] == '카드+현금' and r['sale']['cardAmount'] == 700000 and r['sale']['cashAmount'] == 70000 and r['sale']['teacher'] == '최서인프로' and r['sale']['memo'] == '수정됨', r)
ms = r.get('membership') or {}
ok('연결 수강권 기간·금액 반영', ms.get('start') == ds(-10) and ms.get('end') == ds(109) and ms.get('paid') == 770000, ms)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
sib = next(x for x in d['memberships'] if x['id'] == MS_LESSON)
ok('결합상품 짝(분리 레슨권) 기간 동기화', sib['start_date'] == ds(-10) and sib['end_date'] == ds(109), sib)
hist = rpc('gm_membership_history', {'p_pin': PIN, 'p_id': MS_MAIN})
ok('수정 이력 남음(구분 수정)', hist.get('ok') and any(x['kind'] == '수정' for x in hist['rows']), hist.get('rows'))
ok('이력 상세 포함', any('기간' in (x.get('detail') or '') and '금액' in (x.get('detail') or '') for x in hist['rows']), [x.get('detail') for x in hist['rows']])
# (c) 횟수 수정 (분리 레슨권의 결제 0원 줄 사용)
sale_l = next(x for x in d['sales_all_top'] if x['member_id'] == TM and x['kind'] == '레슨' and x['memo'] == '결합상품 분리 (0원)')
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_l['id']), 'p_patch': {'total': 20, 'remain': 18}})
ok('updatePaymentDetail 횟수 수정 ok', r.get('ok') is True and (r.get('membership') or {}).get('total') == 20 and r['membership'].get('remain') == 18, r)
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_l['id']), 'p_patch': {'total': 20, 'remain': 25}})
ok('잔여>총 횟수 거부', bad.get('ok') is False and '클 수 없습니다' in bad.get('message', ''), bad)
# 되돌리기: 22/22
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_l['id']), 'p_patch': {'total': 22, 'remain': 22, 'startDate': ds(0), 'endDate': ds(119)}})
ok('횟수·기간 원복 ok', r.get('ok') is True and r['membership']['remain'] == 22, r)
# (d) 연결 수강권 없는 결제(락커)도 기간 수정 가능 (v10.28: 락커 기간 = 결제일/시작일)
sale_lk = next(x for x in d['sales_all_top'] if x['member_id'] == TM and x['kind'] == '락커')
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_lk['id']), 'p_patch': {'startDate': ds(-3), 'endDate': ds(80)}})
d2 = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
la2 = next(x for x in d2['locker_assign'] if x['locker_no'] == 1 and x['member_id'] == TM and x['status'] == '사용')
sale_lk_row = next(x for x in d2['sales_all_top'] if x['id'] == sale_lk['id'])
ok('락커 결제 기간 수정 ok — 락커 배정 기간·매출 period 반영', r.get('ok') is True and la2['start_date'] == ds(-3) and la2['end_date'] == ds(80) and sale_lk_row.get('period') == dot_range(ds(-3), ds(80)), (r, la2, sale_lk_row.get('period')))
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_lk['id']), 'p_patch': {'total': 5}})
ok('락커 결제 횟수 수정 거부', bad.get('ok') is False and '락커 결제는' in bad.get('message', ''), bad)
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_lk['id']), 'p_patch': {'startDate': ds(0), 'endDate': ds(59)}})
ok('락커 기간 원복 ok', r.get('ok') is True and r['sale'].get('period') == dot_range(ds(0), ds(59)), r)
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_lk['id']), 'p_patch': {'memo': '락커 메모 수정', 'method': '현금', 'amount': 20000, 'discount': 0, 'cardAmount': 0, 'cashAmount': 20000, 'unpaid': 0}})
ok('락커 결제 정보 수정 ok(현금)', r.get('ok') is True and r['sale']['method'] == '현금' and r['sale']['cashAmount'] == 20000 and r['sale']['memo'] == '락커 메모 수정', r)

print('== 5b. 결제 상세 수정 — 상품 변경(v10.20) ==')
r = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {
    'name': '상품변경회원', 'phone': '010-4444-2222', 'gender': '여', 'teacher': '이원프로', 'group': '체험',
    'items': [{'priceId': 'PR015'}], 'startDate': TODAY, 'paymentMethod': '카드', 'splitCombo': False, 'memo': '상품변경테스트'}})
ok('상품변경회원 등록(주간 이용권 3개월)', r.get('ok') is True, r)
TM_PRD = r.get('memberId'); MS_PRD = r.get('membershipId')
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_PRD})
msp = nh.get('membership') or {}
ok('변경 전: 주간 이용권 3개월 · PRD03/PR015 · 07:00~15:00 · 오전권 · 기간제', nh.get('ok') is True and msp.get('name') == '주간 이용권 3개월' and msp.get('priceId') == 'PR015' and msp.get('productId') == 'PRD03' and msp.get('windowStart') == '07:00' and msp.get('windowEnd') == '15:00' and msp.get('windowKind') == '오전권' and msp.get('window') == '07:00~15:00' and msp.get('sessionBased') is False and msp.get('end') == ds(89), msp)
lkp = rpc('gm_kiosk_lookup', {'p_suffix': '2222'})
mit = next(x for x in lkp['matches'][0]['memberships'] if x['id'] == MS_PRD)
ok('키오스크 조회: 변경 전 오전권 07:00~15:00', mit['windowStart'] == '07:00' and mit['windowEnd'] == '15:00' and mit['windowKind'] == '오전권', mit)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
sale_prd = next(x for x in d['sales_all_top'] if x['member_id'] == TM_PRD and x['kind'] == '신규')
row_prd = sale_prd['id']
ok('상품변경회원 매출 390000 · 주간 이용권 3개월', float(sale_prd['amount']) == 390000 and sale_prd['membership_name'] == '주간 이용권 3개월', sale_prd)
# (a) 거부 검증
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_prd), 'p_patch': {'priceId': 'PR999'}})
ok('없는 상품(가격행)으로 변경 거부', bad.get('ok') is False and '찾을 수 없습니다' in bad.get('message', ''), bad)
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_l['id']), 'p_patch': {'priceId': 'PR006'}})
ok('결합상품 분리 레슨권은 상품 변경 거부', bad.get('ok') is False and '분리 레슨권' in bad.get('message', ''), bad)
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_lk['id']), 'p_patch': {'priceId': 'PR006'}})
ok('연결 수강권 없는 락커 결제는 상품 변경 거부', bad.get('ok') is False and '연결된 수강권이 없어' in bad.get('message', ''), bad)
# (b) 주간 이용권 3개월 → 종일 이용권 3개월 (추가금 60,000원: 390,000 → 450,000)
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_prd), 'p_patch': {
    'priceId': 'PR006', 'amount': 450000, 'discount': 0, 'method': '카드', 'cardAmount': 450000, 'cashAmount': 0, 'unpaid': 0,
    'startDate': TODAY, 'endDate': ds(89)}})
msp = r.get('membership') or {}
ok('상품 변경 ok: 주간 이용권 3개월 → 종일 이용권 3개월 (07:00~15:00 → 07:00~23:00)', r.get('ok') is True and msp.get('name') == '종일 이용권 3개월' and msp.get('priceId') == 'PR006' and msp.get('productId') == 'PRD02' and msp.get('months') == 3 and msp.get('sessionBased') is False and msp.get('windowStart') == '07:00' and msp.get('windowEnd') == '23:00' and msp.get('windowKind') == '종일권' and msp.get('window') == '07:00~23:00' and msp.get('paid') == 450000 and msp.get('end') == ds(89), r)
ok('매출 행 새 상품명 · 금액 · 카드 450000', r['sale']['product'] == '종일 이용권 3개월' and r['sale']['amount'] == 450000 and r['sale']['cardAmount'] == 450000 and r['sale']['method'] == '카드', r.get('sale'))
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
msp_row = next(x for x in d['memberships'] if x['id'] == MS_PRD)
ok('수강권 행: price_id PR006 · product_id PRD02 · 이름·분류 · 메모 [상품변경]', msp_row['price_id'] == 'PR006' and msp_row['product_id'] == 'PRD02' and msp_row['name'] == '종일 이용권 3개월' and msp_row['category'] == 'GDR' and msp_row['months'] == 3 and '[상품변경]' in msp_row['memo'] and '주간 이용권 3개월 → 종일 이용권 3개월' in msp_row['memo'], msp_row.get('memo'))
sale_prd2 = next(x for x in d['sales_all_top'] if x['id'] == row_prd)
ok('매출내역 상품명 갱신 · 수강권 연결 유지', sale_prd2['member_id'] == TM_PRD and sale_prd2['membership_name'] == '종일 이용권 3개월' and float(sale_prd2['amount']) == 450000, sale_prd2.get('membership_name'))
hh = rpc('gm_membership_history', {'p_pin': PIN, 'p_id': MS_PRD})
row_hist = next((x for x in hh['rows'] if x['kind'] == '상품변경'), None)
ok('수강권 이력: 구분 상품변경 · 상품·가격행·입장시간 상세 · 금액 450000', row_hist is not None and '주간 이용권 3개월 → 종일 이용권 3개월' in row_hist['detail'] and 'PR015 → PR006' in row_hist['detail'] and '07:00~15:00 → 07:00~23:00' in row_hist['detail'] and row_hist['amount'] == 450000, hh.get('rows'))
lkp = rpc('gm_kiosk_lookup', {'p_suffix': '2222'})
mit = next(x for x in lkp['matches'][0]['memberships'] if x['id'] == MS_PRD)
ok('키오스크 출석제한 즉시 종일권(07:00~23:00) 반영', mit['windowStart'] == '07:00' and mit['windowEnd'] == '23:00' and mit['windowKind'] == '종일권' and mit['window'] == '07:00~23:00', mit)
# (c) p_price_id 별칭 + 기간(개월)이 바뀌면 종료일 자동 계산(시작+개월×30−1)
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_prd), 'p_patch': {
    'p_price_id': 'PR007', 'amount': 690000, 'cardAmount': 690000}})
msp = r.get('membership') or {}
ok('p_price_id 별칭: 종일 이용권 6개월 · 종료일 자동 +179일 · 690000', r.get('ok') is True and msp.get('name') == '종일 이용권 6개월' and msp.get('months') == 6 and msp.get('end') == ds(179) and msp.get('priceId') == 'PR007' and msp.get('paid') == 690000, r)
# (d) 횟수제 상품(레슨권 3개월 20회)으로 변경 → 총/잔여 횟수 채우고 횟수제 Y
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_prd), 'p_patch': {'priceId': 'PR003', 'amount': 580000, 'cardAmount': 580000}})
msp = r.get('membership') or {}
ok('횟수제(레슨권 3개월 20회)로 변경: 총20/잔여20 · 횟수제 Y · 종료일 +89일', r.get('ok') is True and msp.get('name') == '레슨권 3개월 20회' and msp.get('productId') == 'PRD01' and msp.get('sessionBased') is True and msp.get('total') == 20 and msp.get('remain') == 20 and msp.get('months') == 3 and msp.get('end') == ds(89), r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_PRD})
ok('num_history: 횟수제 Y · 총20/잔여20/출석0', nh.get('ok') is True and nh.get('sessionBased') is True and nh.get('total') == 20 and nh.get('remain') == 20 and nh.get('attended') == 0, nh)
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_prd), 'p_patch': {'priceId': 'PR005', 'total': 5}})
ok('기간제 상품으로 바꾸며 횟수 지정은 거부', bad.get('ok') is False and '기간제' in bad.get('message', ''), bad)
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_prd), 'p_patch': {'priceId': 'PR005', 'amount': 220000, 'cardAmount': 220000, 'startDate': TODAY, 'endDate': ds(29)}})
msp = r.get('membership') or {}
ok('기간제(종일 이용권 1개월)로 되돌리기: 총0/잔여0 · 횟수제 N', r.get('ok') is True and msp.get('name') == '종일 이용권 1개월' and msp.get('sessionBased') is False and msp.get('total') == 0 and msp.get('remain') == 0 and msp.get('months') == 1 and msp.get('end') == ds(29), r)
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(row_prd), 'p_patch': {'priceId': 'PR005', 'memo': '같은 상품 재선택'}})
ok('현재와 같은 상품이면 일반 수정(상품 변경 없음)', r.get('ok') is True and r['membership']['name'] == '종일 이용권 1개월' and r['sale']['memo'] == '같은 상품 재선택' and all(x['kind'] != '상품변경' or '같은' not in (x.get('detail') or '') for x in rpc('gm_membership_history', {'p_pin': PIN, 'p_id': MS_PRD})['rows']), r)

print('== 6. 락커 배정·변경·반납 ==')
# 2번 락커는 실제 회원이 쓰고 있을 수 있으므로 락커경쟁자는 비어 있는 번호를 씁니다.
_used_lockers = set(x['locker_no'] for x in base0.get('locker_assign', []) if x.get('status') == '사용')
FREE_FOR_TMO = next(str(n) for n in (7, 8, 9, 10, 11, 12) if n not in _used_lockers)
r = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': '3', 'p_member_id': TM, 'p_months': '1', 'p_memo': '추가', 'p_locker_pin': '1111',
                             'p_pay': {'paymentMethod': '카드', 'cardAmount': '', 'cashAmount': ''}})
ok('assignLocker 3번 ok(상단 10000×1)', r.get('ok') is True and r.get('lockerNo') == 3 and r.get('amount') == 10000 and r.get('end') == ds(29) and r.get('method') == '카드', r)
rt = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {'name': '락커경쟁자', 'phone': '010-7777-6666', 'gender': '남', 'items': [{'priceId': 'PR018'}], 'startDate': TODAY, 'paymentMethod': '카드', 'splitCombo': False}})
ok('락커경쟁자 회원 등록', rt.get('ok') is True, rt)
TMO = rt.get('memberId')
bad = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': '1', 'p_member_id': TMO, 'p_months': '1', 'p_locker_pin': '', 'p_pay': {'paymentMethod': '카드'}})
ok('이미 남이 쓰는 락커(1번) 배정 거부', bad.get('ok') is False and '사용 중' in bad.get('message', ''), bad)
r2 = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': FREE_FOR_TMO, 'p_member_id': TMO, 'p_months': '1', 'p_locker_pin': '', 'p_pay': {'paymentMethod': '카드'}})
ok('락커경쟁자 락커 %s번 배정 ok' % FREE_FOR_TMO, r2.get('ok') is True and r2.get('lockerNo') == int(FREE_FOR_TMO), r2)
r = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': '3', 'p_member_id': TM, 'p_months': '1', 'p_memo': '연장', 'p_locker_pin': '', 'p_pay': {'paymentMethod': '현금'}})
ok('같은 회원 락커 3번 연장(기존 종료일 다음날부터)', r.get('ok') is True and r.get('end') == ds(59) and r.get('method') == '현금', r)
# 4칸 제한
r4 = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': '4', 'p_member_id': TM, 'p_months': '1', 'p_locker_pin': '', 'p_pay': {'paymentMethod': '카드'}})
ok('락커 3칸째(4번) 배정 ok', r4.get('ok') is True, r4)
r5 = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': '5', 'p_member_id': TM, 'p_months': '1', 'p_locker_pin': '', 'p_pay': {'paymentMethod': '카드'}})
ok('한 회원 3칸 초과 거부', r5.get('ok') is False and '3칸' in r5.get('message', ''), r5)
r = rpc('gm_release_locker', {'p_pin': PIN, 'p_no': '4'})
ok('releaseLocker 4번 ok', r.get('ok') is True, r)
r = rpc('gm_change_locker', {'p_pin': PIN, 'p_from': '3', 'p_to': '4', 'p_memo': '', 'p_locker_pin': ''})
ok('changeLocker 3→4 ok', r.get('ok') is True and r.get('from') == 3 and r.get('to') == 4 and r.get('pin') == '' and r.get('end') == ds(59), r)
r = rpc('gm_change_locker', {'p_pin': PIN, 'p_from': '4', 'p_to': FREE_FOR_TMO, 'p_memo': '', 'p_locker_pin': ''})
ok('남의 락커(%s번)로 변경 거부' % FREE_FOR_TMO, r.get('ok') is False and '사용 중' in r.get('message', ''), r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
a3 = [x for x in d['locker_assign'] if x['locker_no'] == 3 and x['member_id'] == TM]
a4 = next(x for x in d['locker_assign'] if x['locker_no'] == 4 and x['member_id'] == TM and x['status'] == '사용')
ok('3번은 반납·4번은 사용(기간 승계)', len(a3) == 1 and a3[0]['status'] == '반납' and a3[0]['return_date'] == TODAY and a4['end_date'] == ds(59) and a4['pin'] == '', (a3, a4))

print('== 6b. 락커 후지정 결제 → 추후 0원 번호 배정 ==')
r = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {
    'name': '후지정회원', 'phone': '010-3232-5656', 'gender': '남', 'teacher': '최서인프로', 'group': '정기회원',
    'items': [{'priceId': 'PR018'}], 'startDate': TODAY,
    'paymentMethod': '카드', 'splitCombo': False,
    'lockerNo': 'DEFERRED', 'lockerMonths': '2', 'lockerFloor': '하단', 'lockerMemo': '후지정 테스트', 'memo': '후지정'}})
ok('registerMember 후지정 락커 ok (pendingLockers 1 · 배정 0)', r.get('ok') is True and len(r.get('pendingLockers') or []) == 1 and len(r.get('lockers') or []) == 0, r)
TM_DEF = r.get('memberId'); PD1 = (r.get('pendingLockers') or [{}])[0].get('id')
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
pend = next((x for x in d.get('pending_lockers', []) if x['id'] == PD1), None)
ok('후지정 행: 하단 2개월 · 30000원 · 배정대기 · sale_id 연결', pend and pend['member_id'] == TM_DEF and pend['floor'] == '하단' and pend['months'] == 2 and float(pend['amount']) == 30000 and pend['status'] == '배정대기' and pend['assigned_locker_no'] == 0 and pend['sale_id'] > 0, pend)
ok('후지정 행 기간: 시작일=신청 시작일(오늘) · 종료일=+59일', pend and pend.get('start_date') == TODAY and pend.get('end_date') == ds(59), pend)
sale_def = next((x for x in d['sales_all_top'] if x['id'] == (pend or {}).get('sale_id')), None)
ok('매출: 락커 · 락커 골프 하단 2개월 · 30000 카드 · 후지정 메모 · period', sale_def and sale_def['kind'] == '락커' and sale_def['membership_name'] == '락커 골프 하단 2개월' and float(sale_def['amount']) == 30000 and sale_def['method'] == '카드' and '후지정' in sale_def['memo'] and sale_def['cancel_at'] == '' and sale_def.get('period') == dot_range(TODAY, ds(59)), sale_def)
ok('후지정만으로는 락커 배정 없음', all(x['member_id'] != TM_DEF for x in d['locker_assign']))
ok('회원 뷰(register 응답)에 pendingLockers 노출', len((r.get('member') or {}).get('pendingLockers') or []) == 1)
_used_now = set(x['locker_no'] for x in d['locker_assign'] if x.get('status') == '사용')
FREE_DEF = next(str(n) for n in range(30, 229) if n not in _used_now)
bad = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': FREE_DEF, 'p_member_id': TMO, 'p_months': '2', 'p_memo': '', 'p_locker_pin': '', 'p_pay': {}, 'p_pending_id': PD1})
ok('다른 회원 후지정 건 배정 거부', bad.get('ok') is False and '다른 회원' in bad.get('message', ''), bad)
bad = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': FREE_DEF, 'p_member_id': TM_DEF, 'p_months': '2', 'p_memo': '', 'p_locker_pin': '', 'p_pay': {}, 'p_pending_id': 'PL999'})
ok('없는 후지정 건 거부', bad.get('ok') is False, bad)
sales_before = [x for x in d['sales_all_top'] if x['member_id'] == TM_DEF]
r = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': FREE_DEF, 'p_member_id': TM_DEF, 'p_months': '1', 'p_memo': '후지정배정', 'p_locker_pin': '2468', 'p_pay': {'paymentMethod': '카드'}, 'p_pending_id': PD1})
ok('후지정 건으로 빈 락커 배정 ok (0원 · 2개월 · usedPending)', r.get('ok') is True and r.get('lockerNo') == int(FREE_DEF) and r.get('amount') == 0 and r.get('usedPending') is True and r.get('method') == '후지정' and r.get('end') == ds(59), r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
la = next((x for x in d['locker_assign'] if x['locker_no'] == int(FREE_DEF) and x['status'] == '사용'), None)
ok('락커 배정 행 생성(회원 · 종료일 +59일 · 비번 2468)', la and la['member_id'] == TM_DEF and la['end_date'] == ds(59) and la['pin'] == '2468', la)
pend2 = next(x for x in d['pending_lockers'] if x['id'] == PD1)
ok('후지정 상태 배정완료 · assigned_locker_no · assigned_at', pend2['status'] == '배정완료' and pend2['assigned_locker_no'] == int(FREE_DEF) and pend2['assigned_at'] != '', pend2)
sales_after = [x for x in d['sales_all_top'] if x['member_id'] == TM_DEF]
ok('배정 시 추가 매출 없음 (중복 결제 0원)', len(sales_after) == len(sales_before), (len(sales_before), len(sales_after)))
ok('원 매출 메모에 배정 번호 기록', next(x for x in sales_after if x['id'] == pend2['sale_id'])['memo'].endswith(FREE_DEF + '번 배정'))
bad = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': FREE_DEF, 'p_member_id': TM_DEF, 'p_months': '2', 'p_memo': '', 'p_locker_pin': '', 'p_pay': {}, 'p_pending_id': PD1})
ok('이미 배정된 후지정 건 재사용 거부', bad.get('ok') is False and '이미' in bad.get('message', ''), bad)
r2 = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM_DEF, 'p_payload': {
    'items': [{'type': 'locker', 'deferred': True, 'lockerNo': 0, 'months': 3, 'floor': '상단'}],
    'paymentMethod': '현금', 'splitCombo': False, 'memo': '후지정2'}})
ok('addMembership 후지정 ok (상단 3개월 30000 현금)', r2.get('ok') is True and r2.get('total') == 30000 and r2.get('method') == '현금' and len(r2.get('pendingLockers') or []) == 1, r2)
PD2 = (r2.get('pendingLockers') or [{}])[0].get('id')
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
p2 = next(x for x in d['pending_lockers'] if x['id'] == PD2)
r = rpc('gm_cancel_sale', {'p_pin': PIN, 'p_row': str(p2['sale_id']), 'p_reason': '후지정 취소 테스트'})
ok('후지정 결제 취소 → pendingCanceled 1 · 안내 문구', r.get('ok') is True and r.get('pendingCanceled') == 1 and '후지정' in r.get('message', ''), r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
p2b = next(x for x in d['pending_lockers'] if x['id'] == PD2)
ok('후지정 상태 취소', p2b['status'] == '취소', p2b)
bad = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': FREE_FOR_TMO, 'p_member_id': TM_DEF, 'p_months': '3', 'p_memo': '', 'p_locker_pin': '', 'p_pay': {}, 'p_pending_id': PD2})
ok('취소된 후지정 건 배정 거부', bad.get('ok') is False and '취소' in bad.get('message', ''), bad)
r3 = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM_DEF, 'p_payload': {'items': [{'type': 'locker', 'deferred': True, 'lockerNo': 0, 'months': 1, 'floor': '상단'}], 'paymentMethod': '카드', 'splitCombo': False}})
r4 = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM_DEF, 'p_payload': {'items': [{'type': 'locker', 'deferred': True, 'lockerNo': 0, 'months': 1, 'floor': '상단'}], 'paymentMethod': '카드', 'splitCombo': False}})
r5 = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM_DEF, 'p_payload': {'items': [{'type': 'locker', 'deferred': True, 'lockerNo': 0, 'months': 1, 'floor': '상단'}], 'paymentMethod': '카드', 'splitCombo': False}})
ok('락커 3칸 제한: 사용1 + 후지정2까지 ok · 세 번째 후지정 거부', r3.get('ok') is True and r4.get('ok') is True and r5.get('ok') is False and '3칸' in r5.get('message', ''), (r3.get('ok'), r4.get('ok'), r5))
r = rpc('gm_delete_member', {'p_pin': PIN, 'p_id': TM_DEF})
ok('후지정 회원 삭제 ok', r.get('ok') is True, r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
ok('회원 삭제 시 후지정 행 연쇄 삭제 · 락커 반납', all(x['member_id'] != TM_DEF for x in d['pending_lockers']) and all(x['member_id'] != TM_DEF or x['status'] != '사용' for x in d['locker_assign']))

print('== 6c. v10.28 락커 후지정 기간 설정(결제일=시작일) · 배정 시 기간 승계 · 결제 상세 수정 ==')
# (1) 신규회원등록: 후지정 시작일을 비우면 결제일이 시작일
r = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {
    'name': '후지정기간', 'phone': '010-4545-6767', 'gender': '남', 'teacher': '최서인프로', 'group': '정기회원',
    'items': [{'priceId': 'PR018'}], 'startDate': TODAY, 'payDate': ds(-2),
    'paymentMethod': '카드', 'splitCombo': False, 'memo': 'v1028 후지정 기간',
    'lockerNo': 'DEFERRED', 'lockerMonths': '2', 'lockerFloor': '상단', 'lockerStartDate': ''}})
ok('후지정(시작일 비움) 등록 ok', r.get('ok') is True and len(r.get('pendingLockers') or []) == 1, r)
TMD = r.get('memberId'); PDA = (r.get('pendingLockers') or [{}])[0].get('id')
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
pa = next(x for x in d['pending_lockers'] if x['id'] == PDA)
ok('시작일 비우면 결제일(-2일)이 시작일 · 종료일 = 시작일+59일', pa.get('start_date') == ds(-2) and pa.get('end_date') == ds(57), pa)
sa = next(x for x in d['sales_all_top'] if x['id'] == pa['sale_id'])
ok('후지정 매출 period = 시작일~종료일', sa.get('period') == dot_range(ds(-2), ds(57)), sa.get('period'))
ok('v10.30 후지정 수강종목 = 락커 골프 상단 2개월 (후지정 표기 없음)', sa.get('membership_name') == '락커 골프 상단 2개월' and '후지정' not in (sa.get('membership_name') or ''), sa.get('membership_name'))
# (2) 결제 상세 수정: 후지정 기간 변경 → pending start/end·매출 period 동기화
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(pa['sale_id']), 'p_patch': {'startDate': ds(-1), 'endDate': ds(70)}})
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
pa2 = next(x for x in d['pending_lockers'] if x['id'] == PDA); sa2 = next(x for x in d['sales_all_top'] if x['id'] == pa['sale_id'])
ok('후지정 결제 상세 기간 수정 → pending·매출 period 동기화', r.get('ok') is True and pa2['start_date'] == ds(-1) and pa2['end_date'] == ds(70) and sa2.get('period') == dot_range(ds(-1), ds(70)), (r, pa2, sa2.get('period')))
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(pa['sale_id']), 'p_patch': {'startDate': ds(10), 'endDate': ds(5)}})
ok('후지정 기간 종료일<시작일 거부', bad.get('ok') is False and '빠릅니다' in bad.get('message', ''), bad)
# (3) 번호 배정(0원): 저장된 후지정 기간을 그대로 승계
_used2 = set(x['locker_no'] for x in d['locker_assign'] if x.get('status') == '사용')
FREE_D2A = next(str(n) for n in range(40, 229) if n not in _used2)
r = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': FREE_D2A, 'p_member_id': TMD, 'p_months': '1', 'p_memo': '', 'p_locker_pin': '', 'p_pay': {}, 'p_pending_id': PDA})
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
la_d = next(x for x in d['locker_assign'] if x['locker_no'] == int(FREE_D2A) and x['status'] == '사용')
ok('배정 시 후지정 기간 그대로 (시작 -1일 · 종료 +70일 · 추가결제 0)', r.get('ok') is True and r.get('amount') == 0 and la_d['start_date'] == ds(-1) and la_d['end_date'] == ds(70) and r.get('end') == ds(70), (r, la_d))
sa_d = next(x for x in d['sales_all_top'] if x['id'] == pa['sale_id'])
ok('v10.30 배정 후 수강종목도 일반 락커 형식 (락커 골프 ... 2개월 · 후지정 없음)', (sa_d.get('membership_name') or '').startswith('락커 골프 ') and sa_d['membership_name'].endswith(' 2개월') and '후지정' not in sa_d['membership_name'], sa_d.get('membership_name'))
# (4) 회원통합결제: 시작일 지정 → 그 시작일 기준 종료일
r = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TMD, 'p_payload': {
    'items': [{'type': 'locker', 'deferred': True, 'lockerNo': 0, 'months': 1, 'floor': '하단', 'startDate': ds(-9)}],
    'payDate': ds(-1), 'paymentMethod': '현금', 'splitCombo': False, 'memo': 'v1028 후지정2'}})
PDB = (r.get('pendingLockers') or [{}])[0].get('id')
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
pb = next(x for x in d['pending_lockers'] if x['id'] == PDB); sb = next(x for x in d['sales_all_top'] if x['id'] == pb['sale_id'])
ok('통합결제 후지정: 지정 시작일(-9일)~+29일 · 매출 period', pb.get('start_date') == ds(-9) and pb.get('end_date') == ds(20) and sb.get('period') == dot_range(ds(-9), ds(20)), (pb, sb.get('period')))
ok('v10.30 통합결제 후지정 수강종목 = 락커 골프 하단 1개월', sb.get('membership_name') == '락커 골프 하단 1개월', sb.get('membership_name'))
# (5) 배정 시 시작일 이어쓰기(p_start_date) → 그 시작일로 재계산
_used3 = set(x['locker_no'] for x in d['locker_assign'] if x.get('status') == '사용')
FREE_D2B = next(str(n) for n in range(40, 229) if n not in _used3)
r = rpc('gm_assign_locker', {'p_pin': PIN, 'p_locker_no': FREE_D2B, 'p_member_id': TMD, 'p_months': '1', 'p_memo': '', 'p_locker_pin': '', 'p_pay': {}, 'p_pending_id': PDB, 'p_start_date': ds(10)})
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
nb = next(x for x in d['locker_assign'] if x['locker_no'] == int(FREE_D2B) and x['status'] == '사용')
pb2 = next(x for x in d['pending_lockers'] if x['id'] == PDB); sb2 = next(x for x in d['sales_all_top'] if x['id'] == pb['sale_id'])
ok('배정 시 시작일 지정(+10일) → 종료일 +39일 · pending·매출 period 반영', r.get('ok') is True and nb['start_date'] == ds(10) and nb['end_date'] == ds(39) and pb2.get('start_date') == ds(10) and pb2.get('end_date') == ds(39) and sb2.get('period') == dot_range(ds(10), ds(39)), (r, nb, pb2))
# (6) 배정 후 결제 상세에서 기간 변경 → 완료된 pending·락커 배정·매출 period 모두 동기화
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(pa['sale_id']), 'p_patch': {'startDate': ds(0), 'endDate': ds(29)}})
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
la_d2 = next(x for x in d['locker_assign'] if x['locker_no'] == int(FREE_D2A) and x['status'] == '사용')
pa3 = next(x for x in d['pending_lockers'] if x['id'] == PDA); sa3 = next(x for x in d['sales_all_top'] if x['id'] == pa['sale_id'])
ok('배정완료 후 결제 상세 기간 수정 → 락커 배정·pending·매출 period 동기화', r.get('ok') is True and la_d2['start_date'] == ds(0) and la_d2['end_date'] == ds(29) and pa3['end_date'] == ds(29) and sa3.get('period') == dot_range(ds(0), ds(29)), (r, la_d2, pa3))
# (7) 회원통합결제에서 결제일만 주고 시작일을 안 주면 결제일이 시작일
r = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TMD, 'p_payload': {
    'items': [{'type': 'locker', 'deferred': True, 'lockerNo': 0, 'months': 1, 'floor': '상단'}],
    'payDate': ds(-5), 'paymentMethod': '카드', 'splitCombo': False}})
PDC = (r.get('pendingLockers') or [{}])[0].get('id')
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
pc = next(x for x in d['pending_lockers'] if x['id'] == PDC)
ok('통합결제 시작일 없음 → 결제일(-5일)이 시작일 · 종료일 +24일', r.get('ok') is True and pc.get('start_date') == ds(-5) and pc.get('end_date') == ds(24), (r, pc))
r = rpc('gm_delete_member', {'p_pin': PIN, 'p_id': TMD})
ok('후지정 기간 테스트 회원 삭제 ok', r.get('ok') is True, r)

print('== 7. 수강권 연장(상품 재등록)·일수 연장 ==')
r = rpc('gm_extend_membership', {'p_pin': PIN, 'p_id': MS_FIX, 'p_payload': {
    'priceId': 'PR005', 'startDate': ds(30), 'paymentMethod': '카드', 'discount': '10000', 'payTeacher': '이원프로', 'payDate': TODAY}})
ok('extendMembership ok(할인 1만)', r.get('ok') is True and r['membership']['start'] == ds(30) and r['membership']['end'] == ds(59) and r['membership']['paid'] == 440000 and r['membership']['regType'] == '재등록', r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_FIX})
ok('연장 후 num_history 잔여 0·총 0 유지', nh.get('ok') and nh['total'] == 0 and nh['remain'] == 0 and nh['sessionBased'] is False, (nh.get('total'), nh.get('remain')))
hh = rpc('gm_membership_history', {'p_pin': PIN, 'p_id': MS_FIX})
ok('연장 이력(구분 연장 · 금액할인 -10000원)', any(x['kind'] == '연장' and x['amount'] == 210000 and '금액할인 -10000원' in (x.get('detail') or '') for x in hh['rows']), hh.get('rows'))
r = rpc('gm_extend_days', {'p_pin': PIN, 'p_id': MS_FIX, 'p_payload': {'days': '5', 'amount': '50000', 'paymentMethod': '카드', 'teacher': '이원프로', 'memo': '보강'}})
ok('extendDays +5일(비용 50000) ok', r.get('ok') is True and r.get('prevEnd') == ds(59) and r.get('newEnd') == ds(64) and r.get('membership', {}).get('end') == ds(64), r)
hh = rpc('gm_membership_history', {'p_pin': PIN, 'p_id': MS_FIX})
ok('일수 연장 이력 남음', any('+5일' in (x.get('period') or '') for x in hh['rows']), [x.get('period') for x in hh['rows']])
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
ok('일수 연장 매출(구분 연장 · 50000)', any(x['member_id'] == TM and x['kind'] == '연장' and float(x['amount']) == 50000 and x['memo'].startswith('연장 5일') for x in d['sales_all_top']), [x for x in d['sales_all_top'] if x['kind'] == '연장'])

print('== 8. 홀딩(연기) 넣기·해제 ==')
r = rpc('gm_set_hold', {'p_pin': PIN, 'p_id': MS_FIX, 'p_hold': True, 'p_payload': {'startDate': ds(-2), 'indefinite': True, 'memo': '부상', 'teacher': '이원프로'}})
ok('무기한 홀딩 ok(종료일 유지)', r.get('ok') is True and r.get('holdIndefinite') is True and r.get('newEnd') == ds(64), r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_FIX})
ok('홀딩 중 상태 = 연기', nh['membership']['status'] == '연기', nh['membership']['status'])
r2 = rpc('gm_set_hold', {'p_pin': PIN, 'p_id': MS_FIX, 'p_hold': True, 'p_payload': {'startDate': TODAY, 'days': '3'}})
ok('이미 홀딩 중이면 다시 홀딩 거부', r2.get('ok') is False and '이미' in r2.get('message', ''), r2)
r = rpc('gm_set_hold', {'p_pin': PIN, 'p_id': MS_FIX, 'p_hold': False, 'p_payload': {'teacher': '이원프로'}})
ok('무기한 홀딩 해제 ok — 멈춘 2일 반영', r.get('ok') is True and r.get('extendedDays') == 2 and r.get('membership', {}).get('end') == ds(66), r)
# 유한 홀딩: 새 수강권(주간 이용권 3개월 = 정책 1회·15일)
rh = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM, 'p_payload': {'items': [{'type': 'ms', 'priceId': 'PR015', 'startDate': TODAY}], 'paymentMethod': '카드', 'splitCombo': False, 'memo': '홀딩테스트'}})
ok('홀딩테스트 수강권(주간 3개월) 등록', rh.get('ok') is True, rh)
MS_HOLD = rh['membershipId']
r = rpc('gm_set_hold', {'p_pin': PIN, 'p_id': MS_HOLD, 'p_hold': True, 'p_payload': {'startDate': TODAY, 'days': '3', 'memo': '휴가'}})
ok('유한 연기 3일 ok(종료일 +3 · 정책 15일)', r.get('ok') is True and r.get('newEnd') == ds(92) and r.get('holdEnd') == ds(2) and r.get('policyDays') == 15 and r.get('overPolicy') is False, r)
r2 = rpc('gm_set_hold', {'p_pin': PIN, 'p_id': MS_HOLD, 'p_hold': True, 'p_payload': {'startDate': TODAY, 'days': '1'}})
ok('연기 횟수 초과 거부(3개월권 1회)', r2.get('ok') is False, r2)
r = rpc('gm_set_hold', {'p_pin': PIN, 'p_id': MS_HOLD, 'p_hold': False, 'p_payload': {}})
ok('당일 연기 해제 → 반영 0일, 종료일 되돌림', r.get('ok') is True and r.get('extendedDays') == 0 and r.get('revertedDays') == 3 and r.get('membership', {}).get('end') == ds(89), r)

print('== 9. 양도(transferMembership) ==')
r = rpc('gm_transfer_membership', {'p_pin': PIN, 'p_id': MS_FIX, 'p_payload': {
    'newMember': {'name': '양수인', 'phone': '010-2222-3333', 'gender': '남', 'teacher': '최서인프로', 'group': '정기회원'},
    'transferDate': TODAY, 'endDate': TODAY, 'startDate': TODAY, 'toEndDate': ds(30),
    'feePayer': '양수인', 'feeCash': '5000', 'feeCard': '10000', 'memo': '테스트양도', 'teacher': '이원프로'}})
ok('transferMembership ok(신규 양수인 등록)', r.get('ok') is True and r.get('newMember') is True and r.get('toName') == '양수인', r)
TM2 = r.get('toMemberId')
ok('양도인 수강권 상태 = 양도 · 종료일 = 양도일(시작일보다 빠르면 시작일로 보정)', r['fromMembership']['status'] == '양도' and r['fromMembership']['end'] == ds(30), r.get('fromMembership'))
ok('양수인 수강권 생성(기간 · 금액 0 · 등록구분 양도)', r['toMembership']['start'] == TODAY and r['toMembership']['end'] == ds(30) and r['toMembership']['paid'] == 0 and r.get('ok'), r.get('toMembership'))
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
ok('양도 수수료 15000 매출(양수인 부담 · 카드+현금)', any(x['kind'] == '양도' and x['member_id'] == TM2 and float(x['amount']) == 15000 and x['method'] == '카드+현금' and float(x['card_amount']) == 10000 and float(x['cash_amount']) == 5000 for x in d['sales_all_top']), [x for x in d['sales_all_top'] if x['kind'] == '양도'])
bad = rpc('gm_transfer_membership', {'p_pin': PIN, 'p_id': MS_FIX, 'p_payload': {'toMemberId': TM2}})
ok('이미 양도된 수강권 재양도 거부', bad.get('ok') is False, bad)
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_l['id']), 'p_patch': {'startDate': ds(0), 'endDate': ds(119)}})
ok('분리 레슨권은 그대로 수정 가능(양도 전 상태)', bad.get('ok') is True, bad)

print('== 10. 레슨 회차 원장·출석·횟수 정리 ==')
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_LESSON})
ok('레슨권 num_history: 총22/출석0/잔여22/mismatch false', nh.get('ok') and nh['total'] == 22 and nh['attended'] == 0 and nh['remain'] == 22 and nh['mismatch'] is False, nh)
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': '', 'date': TODAY, 'plan': '14:00', 'visit': '', 'memo': 'OT'}]})
ok('saveLessonRows 새 회차 1건 → 잔여 21', r.get('ok') is True and r.get('added') == 1 and r.get('remain') == 21 and r['membership']['remain'] == 21, r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_LESSON})
ok('num_history 에 회차 1건(레슨예약 · 카운트 · 1번)', len(nh['sessions']) == 1 and nh['sessions'][0]['result'] == '레슨예약' and nh['sessions'][0]['counts'] is True and nh['sessions'][0]['no'] == 1 and nh['attended'] == 1 and nh['remain'] == 21 and nh['mismatch'] is False, nh['sessions'])
s0 = nh['sessions'][0]
ok('v10.21: 예약시간만 넣고 방문시간 공백 → 방문시간 자동입력 없음(--:--) · at=날짜만', s0['plan'] == '14:00' and s0['inTime'] == '' and s0['at'] == TODAY, s0)
ATT1 = nh['sessions'][0]['row']
# 같은 값으로 다시 저장 → 바뀐 내용 없음
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': str(ATT1), 'date': TODAY, 'plan': '14:00', 'visit': '', 'memo': 'OT'}]})
ok('동일 내용 저장은 skipped(잔여 유지)', r.get('ok') is True and r.get('skipped') == 1 and r.get('remain') == 21, r)
# v10.20: 24시간제 시간 저장 (오전/오후 없이 HH:MM)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_LESSON})
ok('24시간 저장 확인: 예약시간 14:00', nh['sessions'][0].get('plan') == '14:00' and nh['sessions'][0].get('date') == TODAY, nh['sessions'][0])
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': str(ATT1), 'date': TODAY, 'plan': '19:30', 'visit': '19:30', 'memo': 'OT'}]})
ok('예약·방문시간 19:30 저장 ok', r.get('ok') is True and r.get('updated') == 1 and r.get('remain') == 21, r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_LESSON})
s0 = next(x for x in nh['sessions'] if x['row'] == ATT1)
ok('num_history: 예약 19:30 · 방문(inTime) 19:30 (24시간)', s0['plan'] == '19:30' and s0['inTime'] == '19:30' and s0['at'].endswith(' 19:30'), s0)
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': str(ATT1), 'date': TODAY, 'plan': '1930', 'visit': '1945', 'memo': 'OT'}]})
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_LESSON})
s0 = next(x for x in nh['sessions'] if x['row'] == ATT1)
ok('숫자만 1930/1945 → 19:30/19:45 로 정규화', r.get('ok') is True and r.get('updated') == 1 and s0['plan'] == '19:30' and s0['inTime'] == '19:45', (r, s0))
bad = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': str(ATT1), 'date': TODAY, 'plan': '25:61', 'visit': '', 'memo': 'OT'}]})
ok('24시간 범위 밖(25:61) 예약시간 거부', bad.get('ok') is False and '24시간' in bad.get('message', ''), bad)
bad = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': str(ATT1), 'date': TODAY, 'plan': '14:00', 'visit': '2460', 'memo': 'OT'}]})
ok('24시간 범위 밖(2460) 방문시간 거부', bad.get('ok') is False and '방문시간' in bad.get('message', ''), bad)
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': str(ATT1), 'date': TODAY, 'plan': '14:00', 'visit': '', 'memo': 'OT'}]})
ok('ATT1 원래 값(14:00 · 방문 없음)으로 복원', r.get('ok') is True and r.get('updated') == 1 and r.get('remain') == 21, r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_LESSON})
s0 = next(x for x in nh['sessions'] if x['row'] == ATT1)
ok('v10.21: 방문시간을 비워 저장하면 다시 빈칸(at=날짜만)', s0['plan'] == '14:00' and s0['inTime'] == '' and s0['at'] == TODAY, s0)
# 수정 (예약시간 변경)
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': str(ATT1), 'date': TODAY, 'plan': '15:00', 'visit': '', 'memo': 'OT'}]})
ok('기존 회차 수정(updated 1, 잔여 유지)', r.get('ok') is True and r.get('updated') == 1 and r.get('remain') == 21, r)
# 두 번째 회차 추가 (다른 날)
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': '', 'date': ds(1), 'plan': '10:00', 'visit': '', 'memo': '개인레슨'}]})
ok('회차 추가 → 잔여 20', r.get('ok') is True and r.get('added') == 1 and r.get('remain') == 20, r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_LESSON})
ATT2 = next(x['row'] for x in nh['sessions'] if x['date'] == ds(1))
# 회차 삭제 (날짜 지우고 저장)
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': str(ATT2), 'date': '', 'plan': '', 'visit': '', 'memo': ''}]})
ok('날짜 지워 저장 → 회차 삭제 + 잔여 복구(21)', r.get('ok') is True and r.get('removed') == 1 and r.get('remain') == 21, r)
# 다른 수강권 기록은 수정 불가 (본 수강권에 임시 출석을 하나 넣어 확인)
r = rpc('gm_add_admin_attendance', {'p_pin': PIN, 'p_member_id': TM, 'p_membership_id': MS_MAIN, 'p_date': TODAY, 'p_time': '0800'})
ok('본 수강권 임시 출석 ok', r.get('ok') is True, r)
ok('v10.21: 오늘 종일권 관리자 출석 → 오늘 레슨예약 자동 출석(lessonStamped=1)', r.get('lessonStamped') == 1 and '레슨 예약 1건도 출석' in (r.get('message') or ''), r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_LESSON})
s0 = next(x for x in nh['sessions'] if x['row'] == ATT1)
ok('v10.21: 자동 출석된 레슨 행 = 결과 레슨 · 방문시간 08:00 · at=TODAY 08:00', s0['result'] == '레슨' and s0['inTime'] == '08:00' and s0['at'] == TODAY + ' 08:00' and s0['plan'] == '15:00', s0)
day_main = rpc('gm_day_attendance', {'p_pin': PIN, 'p_member_id': TM, 'p_date': TODAY})
OTHER_ATT = next(x['row'] for x in day_main['rows'] if x['membershipId'] == MS_MAIN)
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [
    {'row': str(OTHER_ATT), 'date': TODAY, 'plan': '09:00', 'visit': '', 'memo': ''}]})
ok('다른 수강권의 출석 기록은 수정 거부', r.get('ok') is False and '다른 수강권' in r.get('message', ''), r)
r = rpc('gm_delete_attendance', {'p_pin': PIN, 'p_row': str(OTHER_ATT)})
ok('임시 출석 삭제(기간제라 복구 없음)', r.get('ok') is True and r.get('restored') is False, r)
# adjustRemain
r = rpc('gm_adjust_remain', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_remain': '20', 'p_reason': '테스트 보정'})
ok('adjustRemain 21→20 ok', r.get('ok') is True and r['membership']['remain'] == 20, r)
bad = rpc('gm_adjust_remain', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_remain': '20', 'p_reason': '같음'})
ok('같은 잔여 횟수 정리 거부', bad.get('ok') is False and '그대로' in bad.get('message', ''), bad)
bad = rpc('gm_adjust_remain', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_remain': '30', 'p_reason': '초과'})
ok('총 횟수 초과 정리 거부', bad.get('ok') is False and '넘을 수 없습니다' in bad.get('message', ''), bad)
bad = rpc('gm_adjust_remain', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_remain': '19', 'p_reason': ''})
ok('정리 사유 없으면 거부', bad.get('ok') is False and '사유' in bad.get('message', ''), bad)
# 관리자 출석 추가(오늘) → [미차감] + 잔여 유지
r = rpc('gm_add_admin_attendance', {'p_pin': PIN, 'p_member_id': TM, 'p_membership_id': MS_LESSON, 'p_date': TODAY, 'p_time': '0930'})
ok('addAdminAttendance 레슨권 → 미차감 안내', r.get('ok') is True and '차감하지 않습니다' in r.get('message', '') and r.get('remain') == 20, r)
day = rpc('gm_day_attendance', {'p_pin': PIN, 'p_member_id': TM, 'p_date': TODAY})
ok('dayAttendance 오늘 2건(자동출석 레슨 + 관리자출석)', day.get('ok') and len(day['rows']) == 2 and sorted(x['result'] for x in day['rows']) == ['관리자출석', '레슨'], day.get('rows'))
att_row = next(x for x in day['rows'] if x['row'] == ATT1)
ok('ATT1 자동출석 확인: 결과 레슨 · 방문 08:00', att_row['result'] == '레슨' and att_row['at'] == TODAY + ' 08:00', att_row)
adm_row = next(x['row'] for x in day['rows'] if x['result'] == '관리자출석')
ok('관리자출석 메모 [미차감]', next(x for x in day['rows'] if x['result'] == '관리자출석')['memo'] == '[미차감]')
# 출석 삭제: PIN 확인 + 레슨예약 행이면 잔여 복구
bad = rpc('gm_delete_attendance', {'p_pin': '0000', 'p_row': str(ATT1)})
ok('출석 삭제 잘못된 PIN 거부', bad.get('ok') is False, bad)
r = rpc('gm_delete_attendance', {'p_pin': PIN, 'p_row': str(ATT1)})
ok('레슨(자동출석) 행 삭제 → 잔여 +1 복구(21)', r.get('ok') is True and r.get('restored') is True and '돌려놓았습니다' in r.get('message', ''), r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_LESSON})
ok('삭제 후 잔여 21 · 회차 1(관리자출석은 회차로 셈)', nh['remain'] == 21 and nh['attended'] == 1, (nh['remain'], nh['attended']))
r = rpc('gm_delete_attendance', {'p_pin': PIN, 'p_row': str(adm_row)})
ok('관리자출석([미차감]) 삭제는 복구 없음', r.get('ok') is True and r.get('restored') is False, r)
bad = rpc('gm_delete_attendance', {'p_pin': PIN, 'p_row': '999999'})
ok('없는 출석 삭제 거부', bad.get('ok') is False, bad)

print('== 10b. 만료 수강권 레슨 예약 차단 (v10.27) ==')
r = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {
    'name': '만료레슨회원', 'phone': '010-1212-3434', 'gender': '남', 'teacher': '이원프로', 'group': '정기회원',
    'items': [{'priceId': 'PR001'}], 'startDate': TODAY, 'paymentMethod': '카드', 'splitCombo': False, 'memo': '만료레슨테스트'}})
ok('만료레슨회원 등록(레슨권 1개월 5회)', r.get('ok') is True, r)
TM_EXP = r.get('memberId'); MS_EXP = r.get('membershipId')
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_EXP, 'p_rows': [
    {'row': '', 'date': ds(-12), 'plan': '14:00', 'visit': '14:00', 'memo': '레슨1'},
    {'row': '', 'date': ds(-11), 'plan': '15:00', 'visit': '15:00', 'memo': '레슨2'}]})
ok('만료 전 회차 2건 등록 → 잔여 3회', r.get('ok') is True and r.get('added') == 2 and r.get('remain') == 3, r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_EXP})
EXP_ROWS = [x['row'] for x in nh['sessions']]
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
sale_exp = next(x for x in d['sales_all_top'] if x['member_id'] == TM_EXP and x['kind'] == '신규')
r = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_exp['id']), 'p_patch': {'startDate': ds(-60), 'endDate': ds(-31)}})
ok('수강권 기간을 지난 날짜로 변경(만료 · 잔여 3회 유지)', r.get('ok') is True and r['membership']['status'] == '만료' and r['membership']['remain'] == 3, r.get('membership'))
bad = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_EXP, 'p_rows': [
    {'row': '', 'date': TODAY, 'plan': '10:00', 'visit': '', 'memo': '새예약'}]})
ok('만료 수강권(잔여 3회) 새 레슨 예약 거부', bad.get('ok') is False and '종료된 수강권은 예약할 수 없습니다' in (bad.get('message') or ''), bad)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_EXP})
ok('거부 후 회차·잔여 그대로(2건 · 잔여 3회 · 상태 만료)', len(nh['sessions']) == 2 and nh['remain'] == 3 and nh['membership']['status'] == '만료', (len(nh['sessions']), nh['remain'], nh['membership']['status']))
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_EXP, 'p_rows': [
    {'row': str(EXP_ROWS[0]), 'date': '', 'plan': '', 'visit': '', 'memo': ''}]})
ok('만료 수강권이라도 기존 회차 삭제는 허용 → 잔여 4회', r.get('ok') is True and r.get('removed') == 1 and r.get('remain') == 4, r)
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_EXP, 'p_rows': [
    {'row': str(EXP_ROWS[1]), 'date': ds(-11), 'plan': '16:00', 'visit': '15:00', 'memo': '레슨2 수정'}]})
ok('만료 수강권 기존 회차 수정은 허용(updated 1)', r.get('ok') is True and r.get('updated') == 1, r)

print('== 11. 결제 취소(PIN 확인) ==')
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
sale_lk2 = next(x for x in d['sales_all_top'] if x['member_id'] == TM and x['kind'] == '락커' and x['memo'] == '락커 메모 수정')
bad = rpc('gm_cancel_sale', {'p_pin': '0000', 'p_row': str(sale_lk2['id']), 'p_reason': '취소'})
ok('결제 취소 잘못된 PIN 거부', bad.get('ok') is False and '비밀번호' in bad.get('message', ''), bad)
r = rpc('gm_cancel_sale', {'p_pin': PIN, 'p_row': str(sale_lk2['id']), 'p_reason': '고객 요청'})
ok('cancelSale ok', r.get('ok') is True and r.get('row') == sale_lk2['id'], r)
bad = rpc('gm_cancel_sale', {'p_pin': PIN, 'p_row': str(sale_lk2['id']), 'p_reason': '또'})
ok('이미 취소된 결제 재취소 거부', bad.get('ok') is False and '이미 취소' in bad.get('message', ''), bad)
bad = rpc('gm_update_payment_detail', {'p_pin': PIN, 'p_row': str(sale_lk2['id']), 'p_patch': {'memo': 'x'}})
ok('취소된 결제 수정 거부', bad.get('ok') is False and '취소된 결제' in bad.get('message', ''), bad)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
cs = next(x for x in d['sales_all_top'] if x['id'] == sale_lk2['id'])
ok('취소 표시(cancel_at · 사유)', cs['cancel_at'] != '' and cs['cancel_reason'] == '고객 요청', cs)

print('== 12. 상품·가격행·수입지출·설정·담당강사 ==')
r = rpc('gm_save_product', {'p_pin': PIN, 'p_payload': {'name': '테스트 상품', 'top': 'LPGA', 'sub': 'GDR', 'sessionUse': True, 'periodUse': True, 'windowStart': '', 'windowEnd': '', 'dailyLimit': 1, 'desc': '임시'}})
ok('saveProduct 새 상품 ok', r.get('ok') is True and r.get('productId', '').startswith('PRD'), r)
NEW_PRD = r.get('productId')
r = rpc('gm_save_price_row', {'p_pin': PIN, 'p_payload': {'productId': NEW_PRD, 'name': '테스트 1회', 'months': '1', 'sessions': '3', 'cash': '50000', 'card': '55000'}})
ok('savePriceRow 새 가격행 ok', r.get('ok') is True and r.get('priceId', '').startswith('PR'), r)
NEW_PR = r.get('priceId')
bad = rpc('gm_save_price_row', {'p_pin': PIN, 'p_payload': {'productId': NEW_PRD, 'cash': '0'}})
ok('금액 0 가격행 거부', bad.get('ok') is False, bad)
r = rpc('gm_set_product_active', {'p_pin': PIN, 'p_id': NEW_PRD, 'p_active': False})
ok('setProductActive 판매중지', r.get('ok') is True and '판매 중지' in r.get('message', ''), r)
bad = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {'name': '판매중지', 'phone': '010-0000-1111', 'priceId': NEW_PR}})
ok('판매 중지 상품 등록 거부', bad.get('ok') is False and '판매 중지' in bad.get('message', ''), bad)
r = rpc('gm_set_product_active', {'p_pin': PIN, 'p_id': NEW_PRD, 'p_active': True})
ok('setProductActive 재개', r.get('ok') is True and '판매' in r.get('message', ''), r)
r = rpc('gm_save_product', {'p_pin': PIN, 'p_payload': {'id': NEW_PRD, 'name': '테스트 상품 수정', 'top': 'LPGA', 'sub': 'GDR', 'periodUse': True, 'sessionUse': True, 'dailyLimit': 2, 'desc': '수정됨'}})
ok('saveProduct 수정 ok', r.get('ok') is True and '수정' in r.get('message', ''), r)
# v10.24 상품·가격행 삭제 (관리자 비밀번호 확인)
bad = rpc('gm_delete_price_row', {'p_pin': '0000', 'p_id': NEW_PR})
ok('가격행 삭제 잘못된 PIN 거부', bad.get('ok') is False and '비밀번호' in bad.get('message', ''), bad)
r = rpc('gm_delete_price_row', {'p_pin': PIN, 'p_id': NEW_PR})
ok('deletePriceRow ok', r.get('ok') is True and r.get('deletedId') == NEW_PR and '삭제' in r.get('message', ''), r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
ok('삭제한 가격행 목록에서 사라짐(가격행 22개)', all(x['id'] != NEW_PR for x in d['prices']) and len(d['prices']) == 22, len(d['prices']))
bad = rpc('gm_delete_price_row', {'p_pin': PIN, 'p_id': NEW_PR})
ok('없는 가격행 삭제 거부', bad.get('ok') is False, bad)
r = rpc('gm_save_price_row', {'p_pin': PIN, 'p_payload': {'productId': NEW_PRD, 'name': '테스트 1회', 'months': '1', 'sessions': '3', 'cash': '50000', 'card': '55000'}})
NEW_PR2 = r.get('priceId')
r = rpc('gm_save_price_row', {'p_pin': PIN, 'p_payload': {'productId': NEW_PRD, 'name': '테스트 3개월', 'months': '3', 'sessions': '0', 'cash': '120000', 'card': '132000'}})
NEW_PR3 = r.get('priceId')
ok('상품 삭제 전 테스트 상품 가격행 2개', bool(NEW_PR2) and bool(NEW_PR3), (NEW_PR2, NEW_PR3))
bad = rpc('gm_delete_product', {'p_pin': '0000', 'p_id': NEW_PRD})
ok('상품 삭제 잘못된 PIN 거부', bad.get('ok') is False and '비밀번호' in bad.get('message', ''), bad)
r = rpc('gm_delete_product', {'p_pin': PIN, 'p_id': NEW_PRD})
ok('deleteProduct ok — 가격행 함께 삭제', r.get('ok') is True and r.get('deletedId') == NEW_PRD and r.get('deletedPrices') == 2 and '삭제' in r.get('message', ''), r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
ok('상품·가격행 원래 4종·22개로 복귀', len(d['products']) == 4 and len(d['prices']) == 22 and all(x['id'] != NEW_PRD for x in d['products']) and all(x['id'] not in (NEW_PR2, NEW_PR3) for x in d['prices']), (len(d['products']), len(d['prices'])))
bad = rpc('gm_delete_product', {'p_pin': PIN, 'p_id': NEW_PRD})
ok('없는 상품 삭제 거부', bad.get('ok') is False, bad)
# 시드 상품·가격행은 그대로 있고 삭제 대상이 원래 상품에 영향 없음
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
ok('기존 상품 4종·가격행 22개 ID 그대로', sorted(x['id'] for x in d['products']) == ['PRD01', 'PRD02', 'PRD03', 'PRD04'] and sorted(x['id'] for x in d['prices']) == ['PR%03d' % n for n in range(1, 23)], sorted(x['id'] for x in d['products']))
r = rpc('gm_add_cash_entry', {'p_pin': PIN, 'p_payload': {'kind': '지출', 'item': '테스트 지출', 'amount': '12345', 'method': '카드', 'date': TODAY, 'memo': 'memo'}})
ok('addCashEntry 지출 ok', r.get('ok') is True and '12,345' not in r.get('message', '') and '12345' in r.get('message', ''), r)
bad = rpc('gm_add_cash_entry', {'p_pin': PIN, 'p_payload': {'kind': '수입', 'item': '', 'amount': '100'}})
ok('addCashEntry 항목 없음 거부', bad.get('ok') is False, bad)
r = rpc('gm_save_settings', {'p_pin': PIN, 'p_patch': {'전달사항': '테스트 전달사항'}})
ok('saveSettings ok', r.get('ok') is True and r.get('settings', {}).get('전달사항') == '테스트 전달사항' and '관리자비밀번호' not in r.get('settings', {}), r)
r = rpc('gm_save_settings', {'p_pin': PIN, 'p_patch': {'전달사항': ''}})

# 담당강사
r = rpc('gm_add_teacher', {'p_pin': PIN, 'p_name': '테스트강사'})
ok('addTeacher ok', r.get('ok') is True and '테스트강사' in r.get('teachers', []), r)
bad = rpc('gm_add_teacher', {'p_pin': PIN, 'p_name': '테스트강사'})
ok('중복 강사 거부', bad.get('ok') is False, bad)
r = rpc('gm_rename_teacher', {'p_pin': PIN, 'p_old': '테스트강사', 'p_new': '테스트강사2', 'p_sync': False})
ok('renameTeacher(sync=false) ok', r.get('ok') is True and '테스트강사2' in r.get('teachers', []) and '테스트강사' not in r.get('teachers', []), r)
r = rpc('gm_set_member_teacher', {'p_pin': PIN, 'p_id': TM, 'p_teacher': '테스트강사2'})
ok('setMemberTeacher ok', r.get('ok') is True, r)
r = rpc('gm_delete_teacher', {'p_pin': PIN, 'p_name': '테스트강사2', 'p_replace': ''})
ok('담당 회원 있으면 deleteTeacher needReplace', r.get('ok') is False and r.get('needReplace') is True, r)
r = rpc('gm_delete_teacher', {'p_pin': PIN, 'p_name': '테스트강사2', 'p_replace': '최서인프로'})
ok('deleteTeacher 대체강사 지정 ok', r.get('ok') is True and '테스트강사2' not in r.get('teachers', []) and r.get('memberCount') == 1, r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
ok('강사 목록 원래 4명으로 복귀', d['teachers'] == ['최서인프로', '이원프로', '이운희프로', '전설의인물'], d['teachers'])
ok('테스트 회원 담당강사 → 최서인프로', next(x for x in d['members'] if x['id'] == TM)['teacher'] == '최서인프로')
r = rpc('gm_assign_teacher', {'p_pin': PIN, 'p_teacher': '이운희프로', 'p_ids': [TM, TM2]})
ok('assignTeacher 일괄 변경 ok', r.get('ok') is True and r.get('count') == 2, r)

print('== 13. 일괄 기간연장 ==')
p = rpc('gm_auto_extend_preview', {'p_payload': {'target': '그룹', 'group': '키즈', 'days': '3'}})
ok('autoExtendPreview 그룹:키즈', p.get('ok') is True and p.get('memberCount') == 1 and p.get('msCount') >= 1 and p.get('label') == '회원그룹 키즈', p)
d0 = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
la_before = next(x for x in d0['locker_assign'] if x['locker_no'] == 4 and x['member_id'] == TM and x['status'] == '사용')
r = rpc('gm_batch_extend', {'p_pin': PIN, 'p_payload': {'target': '그룹', 'group': '키즈', 'days': '3', 'membership': True, 'locker': True, 'memo': '휴관'}})
ok('batchExtend ok(키즈 1명 · 수강권 4건 · 락커 2칸)', r.get('ok') is True and r.get('msCount') == 4 and r.get('lockerCount') == 2 and r.get('memberCount') == 1, r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
la_after = next(x for x in d['locker_assign'] if x['locker_no'] == 4 and x['member_id'] == TM and x['status'] == '사용')
ok('락커 종료일 +3일', la_after['end_date'] == (datetime.date.fromisoformat(la_before['end_date']) + datetime.timedelta(days=3)).isoformat(), (la_before['end_date'], la_after['end_date']))
ok('extend_log 기록됨', any(x['target'] == '그룹:키즈' and x['days'] == 3 and x['reason'] == '휴관' and x['locker_count'] == 2 and x['ms_count'] == 4 for x in d['extend_top']), d['extend_top'])
bad = rpc('gm_batch_extend', {'p_pin': PIN, 'p_payload': {'target': '그룹', 'group': '키즈', 'days': '3', 'memo': ''}})
ok('연장 사유 없으면 거부', bad.get('ok') is False and '사유' in bad.get('message', ''), bad)
bad = rpc('gm_batch_extend', {'p_pin': PIN, 'p_payload': {'target': '그룹', 'group': '없는그룹', 'days': '3', 'memo': 'x'}})
ok('대상 없으면 거부', bad.get('ok') is False, bad)

print('== 14. 키오스크 (checkinInfo · lookupCheckin · doCheckin) ==')
ki = rpc('gm_kiosk_info', {})
ok('kiosk_info ok', ki.get('ok') is True and ki.get('academy') == '레이크프리미엄골프아카데미' and ki.get('today') == TODAY and ki.get('cooldown') == 10, ki)
lk = rpc('gm_kiosk_lookup', {'p_suffix': '7788'})
ok('lookupCheckin 뒤 4자리 7788 → 테스트회원', lk.get('ok') is True and len(lk['matches']) == 1 and lk['matches'][0]['name'] == '테스트회원', lk)
mt = lk['matches'][0]
ok('락커 표시(1, 4번)', mt['lockerText'] == '1, 4번' and mt['lockers'] == [1, 4], mt)
ok('수강권 정렬(유효 먼저) · 필드 존재', all(k in mt['memberships'][0] for k in ('id', 'name', 'status', 'remain', 'total', 'sessionBased', 'daysLeft', 'end', 'window', 'windowKind', 'windowStart', 'windowEnd', 'windowOk', 'dailyLimit', 'todayCount', 'lastAt', 'blocker', 'waitMinutes', 'pickable')))
bad = rpc('gm_kiosk_lookup', {'p_suffix': '0000'})
ok('없는 번호 lookup ok=false', bad.get('ok') is False and bad.get('matches') == [], bad)
bad = rpc('gm_kiosk_lookup', {'p_suffix': '77'})
ok('4자리 미만 lookup 거부', bad.get('ok') is False and '4자리' in bad.get('message', ''), bad)

# 오늘 레슨 예약을 하나 넣고(현재 시각 근처) 키오스크 레슨 출석
now_hm = (datetime.datetime.utcnow() + datetime.timedelta(hours=9)).strftime('%H:%M')
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_LESSON, 'p_rows': [{'row': '', 'date': TODAY, 'plan': now_hm, 'visit': '', 'memo': '개인레슨'}]})
ok('오늘 레슨예약 추가 ok', r.get('ok') is True and r.get('added') == 1, r)
# 잔여 21 → 20
lk = rpc('gm_kiosk_lookup', {'p_suffix': '7788'})
les_item = next(x for x in lk['matches'][0]['memberships'] if x['id'] == MS_LESSON)
ok('레슨권 lookup: pickable · blocker 없음 · todayCount 0', les_item['pickable'] is True and les_item['blocker'] == '' and les_item['todayCount'] == 0, les_item)
# 레슨권 출석 처리
ck = rpc('gm_kiosk_checkin', {'p_member_id': TM, 'p_membership_id': MS_LESSON})
ok('kiosk_checkin 레슨권 → 레슨 출석 완료', ck.get('ok') is True and ck.get('result') == '레슨' and ck.get('alreadyCheckedIn') is False, ck)
ok('레슨 남은횟수/오늘 레슨 예약 문구 포함', ck.get('lessonRemainText') == '20 / 22회' or ck.get('lessonRemainText') == '19 / 22회' or '/ 22회' in (ck.get('lessonRemainText') or ''), ck.get('lessonRemainText'))
ok('lessonPasses · lessonBookings 응답', isinstance(ck.get('lessonPasses'), list) and len(ck['lessonPasses']) >= 1 and isinstance(ck.get('lessonBookings'), list), (ck.get('lessonPasses'), ck.get('lessonBookings')))
ok('lesson.note 안내', '차감됩니다' in (ck.get('note') or ''), ck.get('note'))
ok('v10.21: 레슨권 출석 완료 팝업에 오늘 레슨 예약 = 출석완료 반영', '출석완료' in (ck.get('lessonBookingText') or ''), ck.get('lessonBookingText'))
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_LESSON})
att = next((x for x in nh['sessions'] if x['date'] == TODAY), None)
ok('출석 기록이 레슨으로 바뀜(잔여 차감 없음)', att and att['result'] == '레슨' and nh['remain'] == 20 and nh['attended'] == 1, (att, nh['remain']))
# 재입실/쿨다운: 레슨권은 dailyLimit 1 → 이미 오늘 1회 레슨 결과(레슨은 isVisitResult) → 다시 찍으면 쿨다운(같은 분) 또는 제한
ck2 = rpc('gm_kiosk_checkin', {'p_member_id': TM, 'p_membership_id': MS_LESSON})
ok('같은 수강권 재태그 → 쿨다운 또는 제한', ck2.get('ok') is False and ck2.get('result') in ('쿨다운', '제한'), ck2.get('result'))
# 일반(기간제) 수강권 출석: MS_UNPAID (주간권 — 현 시간대 07:00~15:00 창 확인)
lk = rpc('gm_kiosk_lookup', {'p_suffix': '7788'})
fix_item = next(x for x in lk['matches'][0]['memberships'] if x['id'] == MS_UNPAID)
ck3 = rpc('gm_kiosk_checkin', {'p_member_id': TM, 'p_membership_id': MS_UNPAID})
if fix_item['windowOk']:
    ok('일반 수강권 키오스크 출석 → 정상', ck3.get('ok') is True and ck3.get('result') == '정상', ck3)
    ok('응답 membership/remaining/locker 필드', ck3['membership']['id'] == MS_UNPAID and 'remaining' in ck3 and ck3.get('locker') == '1, 4', ck3)
    ck4 = rpc('gm_kiosk_checkin', {'p_member_id': TM, 'p_membership_id': MS_UNPAID})
    ok('곧바로 재태그 → 쿨다운', ck4.get('ok') is False and ck4.get('result') == '쿨다운', ck4)
else:
    ok('창 밖 일반 수강권 → 시간제한 + headline/windowText', ck3.get('ok') is False and ck3.get('result') == '시간제한' and ck3.get('headline') == '입장가능한 시간이 아닙니다.' and '~' in (ck3.get('windowText') or ''), ck3)

# v10.21: 오늘 레슨이 있는 회원이 종일 이용권만 터치출석해도 레슨예약 행에 실제 방문시간이 기록되고 레슨 출석 처리된다
regL = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {
    'name': '레슨자동회원', 'phone': '010-8888-6644', 'gender': '남', 'teacher': '최서인프로', 'group': '정기회원',
    'items': [{'priceId': 'PR010'}], 'startDate': TODAY,
    'paymentMethod': '카드', 'splitCombo': True, 'memo': '레슨자동'}})
ok('레슨자동회원 등록 ok(종일 이용권+분리 레슨권)', regL.get('ok') is True and bool(regL.get('lessonMembershipId')), regL)
TM_L = regL.get('memberId'); MS_L_MAIN = regL.get('membershipId'); MS_L_LESSON = regL.get('lessonMembershipId')
r = rpc('gm_save_lesson_rows', {'p_pin': PIN, 'p_id': MS_L_LESSON, 'p_rows': [
    {'row': '', 'date': TODAY, 'plan': '14:00', 'visit': '', 'memo': '개인레슨'}]})
ok('레슨자동회원 오늘 레슨예약(14:00 · 방문시간 빈칸) 추가', r.get('ok') is True and r.get('added') == 1, r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_L_LESSON})
s0 = nh['sessions'][0]
ok('v10.21: 방문시간 빈칸(--:--) · at=날짜만 (예약시간 14:00 자동복사 없음)', s0['plan'] == '14:00' and s0['inTime'] == '' and s0['at'] == TODAY and s0['result'] == '레슨예약', s0)
lkL = rpc('gm_kiosk_lookup', {'p_suffix': '6644'})
main_item = next(x for x in lkL['matches'][0]['memberships'] if x['id'] == MS_L_MAIN)
ckL = rpc('gm_kiosk_checkin', {'p_member_id': TM_L, 'p_membership_id': MS_L_MAIN})
if main_item['windowOk']:
    ok('종일 이용권 터치출석 → 정상', ckL.get('ok') is True and ckL.get('result') == '정상' and ckL.get('alreadyCheckedIn') is False, ckL)
    ok('v10.21: 터치출석 1번으로 레슨까지 자동 출석(lessonStamped=1 · 안내문구)', ckL.get('lessonStamped') == 1 and '레슨 1건도 출석완료' in (ckL.get('message') or ''), (ckL.get('message'), ckL.get('lessonStamped')))
    ok('v10.21: 팝업 오늘 레슨 예약 = 14:00 (최서인프로) · 출석완료', '14:00' in (ckL.get('lessonBookingText') or '') and '출석완료' in (ckL.get('lessonBookingText') or ''), ckL.get('lessonBookingText'))
    nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_L_LESSON})
    s0 = nh['sessions'][0]
    hm = s0['inTime']
    ok('v10.21: 레슨예약 행 자동 출석 — 결과 레슨 · 방문시간 = 실제 출석 시각(HH:MM) · at=TODAY HH:MM',
       s0['result'] == '레슨' and bool(re.match(r'^\d{2}:\d{2}$', hm)) and s0['at'] == TODAY + ' ' + hm and hm == ckL.get('checkedAt', '')[11:16] and s0['plan'] == '14:00', (s0, ckL.get('checkedAt')))
    ok('v10.21: 레슨 잔여 횟수 유지(자동 출석으로 추가 차감 없음)', nh['remain'] == 21 and nh['attended'] == 1 and nh['mismatch'] is False, nh)
    ckL2 = rpc('gm_kiosk_checkin', {'p_member_id': TM_L, 'p_membership_id': MS_L_LESSON})
    ok('레슨권도 오늘 출석 완료로 처리되어 다시 찍으면 쿨다운/제한', ckL2.get('ok') is False and ckL2.get('result') in ('쿨다운', '제한'), ckL2.get('result'))
else:
    ok('종일 이용권 시간 밖 → 시간제한(레슨예약 그대로)', ckL.get('ok') is False and ckL.get('result') == '시간제한', ckL)
    nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_L_LESSON})
    ok('시간제한이면 레슨예약 유지(방문시간 빈칸)', nh['sessions'][0]['result'] == '레슨예약' and nh['sessions'][0]['inTime'] == '', nh['sessions'][0])

print('== 15. 회원 수정·환불·삭제 ==')
r = rpc('gm_update_member', {'p_pin': PIN, 'p_id': TM, 'p_patch': {'name': '테스트회원수정', 'phone': '010-9999-7788', 'memo': '메모수정', 'address': '성남시', 'point': '500'}})
ok('updateMember ok', r.get('ok') is True and r['member']['name'] == '테스트회원수정' and r['member']['address'] == '성남시' and r['member']['point'] == 500, r)
bad = rpc('gm_update_member', {'p_pin': PIN, 'p_id': TM, 'p_patch': {'name': '  '}})
ok('빈 이름 수정 거부', bad.get('ok') is False, bad)

# 환불: 방금 등록한 유료 수강권(MS_FIX 는 양도됨) → 새로 하나 등록해 환불
r = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM2, 'p_payload': {'items': [{'type': 'ms', 'priceId': 'PR018', 'startDate': TODAY}], 'paymentMethod': '카드', 'splitCombo': False, 'memo': '환불대상'}})
ok('환불대상 수강권 등록(쿠폰 1회 30,000)', r.get('ok') is True, r)
MS_REF = r['membershipId']
pv = rpc('gm_refund_preview', {'p_pin': PIN, 'p_id': MS_REF})
ok('refundPreview 필드', pv.get('ok') is True and pv.get('paid') == 30000 and pv.get('usedDays') == 0 and 'formula' in pv, pv)
r = rpc('gm_refund_membership', {'p_pin': PIN, 'p_id': MS_REF, 'p_method': '카드', 'p_custom': ''})
ok('refundMembership(자동계산) ok — 30000 − 위약금 10% 3000 = 27000', r.get('ok') is True and r.get('refund') == 27000, r)
nh = rpc('gm_num_history', {'p_pin': PIN, 'p_id': MS_REF})
ok('환불 상태 · 종료일 오늘', nh['membership']['status'] == '환불' and nh['membership']['end'] == TODAY, nh.get('membership'))
bad = rpc('gm_refund_membership', {'p_pin': PIN, 'p_id': MS_REF, 'p_method': '카드', 'p_custom': ''})
ok('이미 환불된 수강권 재환불 거부', bad.get('ok') is False, bad)
bad = rpc('gm_extend_membership', {'p_pin': PIN, 'p_id': MS_REF, 'p_payload': {'priceId': 'PR018'}})
ok('환불 수강권 연장 거부', bad.get('ok') is False, bad)
# 환불 시 그 회원 락커 반납: TM2는 락커 없음 → TM의 락커 확인용으로 TM의 미납수납 수강권(MS_UNPAID) 환불
r = rpc('gm_refund_membership', {'p_pin': PIN, 'p_id': MS_UNPAID, 'p_method': '현금', 'p_custom': '120000'})
ok('환불금 직접 입력(120000) ok', r.get('ok') is True and r.get('refund') == 120000, r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
oks = [x for x in d['locker_assign'] if x['member_id'] == TM and x['status'] == '사용']
ok('환불 시 회원의 사용 중 락커 모두 반납', len(oks) == 0, oks)

# 회원 삭제(신규 임시 회원) — PIN 확인 + 하위 데이터 연쇄 삭제
r = rpc('gm_register_member', {'p_pin': PIN, 'p_payload': {'name': '삭제테스트', 'phone': '010-5555-4444', 'gender': '남', 'items': [{'priceId': 'PR018'}], 'startDate': TODAY, 'paymentMethod': '현금', 'splitCombo': False, 'lockerNo': '6', 'lockerMonths': '1', 'lockerPin': '9'}})
ok('삭제테스트 회원 등록 ok', r.get('ok') is True, r)
TM3 = r['memberId']; MS3 = r['membershipId']
r = rpc('gm_add_admin_attendance', {'p_pin': PIN, 'p_member_id': TM3, 'p_membership_id': MS3, 'p_date': TODAY, 'p_time': '1000'})
ok('삭제테스트 관리자출석 ok', r.get('ok') is True, r)
bad = rpc('gm_delete_member', {'p_pin': '0000', 'p_id': TM3})
ok('회원 삭제 잘못된 PIN 거부', bad.get('ok') is False, bad)
r = rpc('gm_delete_member', {'p_pin': PIN, 'p_id': TM3})
ok('deleteMember ok', r.get('ok') is True and '삭제' in r.get('message', ''), r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
ok('회원·수강권·매출·출석·이력 연쇄 삭제', all(x['id'] != TM3 for x in d['members']) and all(x['member_id'] != TM3 for x in d['memberships']) and all(x['member_id'] != TM3 for x in d['sales_all_top']) and all(x['member_id'] != TM3 for x in d['attendance_top']) and all(x['locker_no'] != 6 or x['status'] != '사용' for x in d['locker_assign']), 'cascade')
ok('락커 6번 반납됨', any(x['locker_no'] == 6 and x['member_id'] == TM3 and x['status'] == '반납' for x in d['locker_assign']))

print('== 16. 수강권 이력·알림 ==')
hh = rpc('gm_membership_history', {'p_pin': PIN, 'p_id': MS_MAIN})
ok('membershipHistory 메타(이름·회원명·건수)', hh.get('ok') and hh.get('name') == '종일 이용권 4개월+레슨22회' and hh.get('memberName') == '테스트회원수정' and hh.get('count') == len(hh['rows']) and hh['count'] >= 1, hh)
# 미납 알림: TM2 의 MS_REF 은 환불됐고, 새로 미납 수강권을 하나 만들어 알림 확인
r = rpc('gm_add_membership', {'p_pin': PIN, 'p_member_id': TM2, 'p_payload': {'items': [{'type': 'ms', 'priceId': 'PR014'}], 'paymentMethod': '미납', 'splitCombo': False, 'memo': '알림테스트'}})
ok('미납 수강권 생성 ok', r.get('ok') is True, r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
al = [x for x in d['alerts_top'] if x['kind'] == '미납' and x['member_id'] == TM2]
ok('미납 알림 자동 생성', len(al) >= 1 and '미납' in al[0]['text'], al[:1])
al_id = al[0]['id'] if al else ''
if al_id:
    r = rpc('gm_mark_alerts_read', {'p_pin': PIN, 'p_ids': [al_id]})
    ok('markAlertsRead 한 건', r.get('ok') is True and r.get('read') == 1, r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
ok('읽음 처리된 알림 확인', any(x['id'] == al_id and x['read_yn'] == '확인' for x in d['alerts_top']))
r = rpc('gm_mark_alerts_read', {'p_pin': PIN, 'p_ids': []})
ok('markAlertsRead 전체 처리', r.get('ok') is True, r)
d = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
eq('읽지 않은 알림 0', d['alert_unread'], 0)

print('== 17. 오늘 출석 1명 기준 집계 (v10.25) ==')
def _today_checkin_rows(adm):
    return [a for a in (adm.get('attendance_top') or [])
            if a.get('date') == TODAY and a.get('result') in ('정상', '재입실', '관리자출석', '레슨')]
def _uniq_members(rows):
    return len({a['member_id'] for a in rows if (a.get('member_id') or '') != ''}) + sum(1 for a in rows if not a.get('member_id'))
admB = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
rowsB = _today_checkin_rows(admB)
kiB = rpc('gm_kiosk_info', {})
ok('v10.25: 키오스크 오늘 출석(checkins) = 오늘 출석한 고유 회원 수',
   kiB.get('checkins') == _uniq_members(rowsB), (kiB.get('checkins'), _uniq_members(rowsB), len(rowsB)))
prev_tm = [a for a in rowsB if a.get('member_id') == TM]
# TM(테스트회원)은 이미 오늘 레슨 출석 1줄이 있음 → 같은 회원으로 종일 이용권 관리자출석 1줄 더 추가
r = rpc('gm_add_admin_attendance', {'p_pin': PIN, 'p_member_id': TM, 'p_membership_id': MS_MAIN, 'p_date': TODAY, 'p_time': '0800'})
ok('v10.25: 같은 회원에 두 번째 출석 줄 추가 ok', r.get('ok') is True, r)
admA = rpc('gm_get_admin_data', {'p_pin': PIN, 'p_month': ''})
rowsA = _today_checkin_rows(admA)
kiA = rpc('gm_kiosk_info', {})
tm_rows = [a for a in rowsA if a.get('member_id') == TM]
ok('v10.25: 출석 줄은 1줄 늘었지만 같은 회원 → 키오스크 오늘 출석(checkins)은 그대로(고유 회원 수)',
   len(rowsA) == len(rowsB) + 1 and kiA.get('checkins') == kiB.get('checkins') == _uniq_members(rowsA),
   (len(rowsB), len(rowsA), kiB.get('checkins'), kiA.get('checkins'), _uniq_members(rowsA)))
ok('v10.25: 한 회원이 오늘 2줄 이상 출석(레슨+관리자출석)해도 오늘 출석은 1명으로 집계',
   len(tm_rows) == len(prev_tm) + 1 and len(tm_rows) >= 2 and _uniq_members(rowsA) < len(rowsA),
   ([a.get('result') for a in tm_rows], _uniq_members(rowsA), len(rowsA)))

print()
print('PASS', PASS, '| FAIL', FAIL)
for n, det in FAILS:
    print('  -', n, '|', det)

# ── 정리 (관리 토큰이 있을 때만): 테스트가 만든 회원·행 제거, 기준 시드는 유지 ──────
if TOKEN and not DRY:
    members = [x for x in (TM, TM2, TM3, globals().get('TMO'), globals().get('TM_PRD'), globals().get('TM_L'), globals().get('TM_DEF'),
                            globals().get('TMN1'), globals().get('TMN2'), globals().get('TMN3'), globals().get('TM_EXP')) if x]
    stmts = []
    if members:
        inlist = ",".join("'%s'" % x for x in members)
        stmts += [
            "delete from public.gm_history where member_id in (%s)" % inlist,
            "delete from public.gm_attendance where member_id in (%s)" % inlist,
            "delete from public.gm_sales where member_id in (%s)" % inlist,
            "delete from public.gm_pending_lockers where member_id in (%s)" % inlist,
            "delete from public.gm_locker_assign where member_id in (%s)" % inlist,
            "delete from public.gm_alerts where member_id in (%s)" % inlist,
            "delete from public.gm_memberships where member_id in (%s)" % inlist,
            "delete from public.gm_members where id in (%s)" % inlist,
        ]
    stmts += [
        "delete from public.gm_extend_log where target = '그룹:키즈'",
        "delete from public.gm_income_expense where item = '테스트 지출'",
        "delete from public.gm_settings where key = '전달사항' and value = ''",
        "delete from public.gm_products where id not in ('PRD01','PRD02','PRD03','PRD04')",
        "delete from public.gm_prices where id not in ('PR001','PR002','PR003','PR004','PR005','PR006','PR007','PR008','PR009','PR010','PR011','PR012','PR013','PR014','PR015','PR016','PR017','PR018','PR019','PR020','PR021','PR022')",
        "delete from public.gm_settings where key not in ('아카데미명','연락처','상단락커요금','하단락커요금','환불위약금율','환불수수료율','일일기준가','재입실대기분','운영시간','정기휴무','관리자비밀번호','강사목록')",
        "update public.gm_settings set value = '[\"최서인프로\",\"이원프로\",\"이운희프로\",\"전설의인물\"]' where key = '강사목록'",
        "delete from public.gm_instructors where name not in ('최서인프로','이원프로','이운희프로','전설의인물')",
        "update public.gm_instructors i set sort_order = v.o from (values ('최서인프로',0),('이원프로',1),('이운희프로',2),('전설의인물',3)) v(n,o) where i.name = v.n",
        "select setval(pg_get_serial_sequence('public.gm_attendance','id'), coalesce((select max(id) from public.gm_attendance),1), (select exists(select 1 from public.gm_attendance)))",
        "select setval(pg_get_serial_sequence('public.gm_sales','id'), coalesce((select max(id) from public.gm_sales),1), (select exists(select 1 from public.gm_sales)))",
    ]
    sql(";\n".join(stmts) + ";")
    print('cleanup done')

sys.exit(1 if FAIL else 0)
