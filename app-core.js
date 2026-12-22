/* ============================================================================
 *  ⛳ 레이크프리미엄골프아카데미 회원관리 — Supabase 버전 공용 코어
 * ----------------------------------------------------------------------------
 *  · 화면(admin.html · checkin.html)과 Supabase RPC(gm_*)를 이어 줍니다.
 *  · 데이터 저장·검증은 모두 gm_* RPC(DB, security definer)가 하고,
 *    여기서는 관리자 화면이 쓰는 뷰(회원 카드·수강권 상태·락커·매출 요약 등)를
 *    기존 Code.gs v10.19 의 규칙 그대로 계산합니다.
 *  · 여기에는 관리자 비밀번호(PIN)가 없습니다. PIN 확인은 DB(gm_check_pin)에서 합니다.
 * ========================================================================== */
(function (global) {
  'use strict';

  var SUPABASE_URL = global.SUPABASE_URL || 'https://ycwupnkpbkvjnzvpdnex.supabase.co';
  var SUPABASE_ANON_KEY = global.SUPABASE_ANON_KEY || 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inljd3VwbmtwYmt2am56dnBkbmV4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc3MTA0ODUsImV4cCI6MjExMzI4NjQ4NX0.2E7nIRBN8_oU3arUSKVMTXL8wy1Vy46dKeKysp27C64';
  var DB_EDITOR_URL = global.DB_EDITOR_URL || 'https://supabase.com/dashboard/project/ycwupnkpbkvjnzvpdnex/editor';

  var ACADEMY_DEFAULT = '레이크프리미엄골프아카데미';
  var ACADEMY_PHONE = '031-815-3788';
  var MEMBER_GROUPS = ['정기회원', '키즈', '체험'];
  var TEACHERS_DEFAULT = ['최서인프로', '이원프로', '이운희프로', '전설의인물'];
  var ACCESS_WINDOWS = { '오전권': ['07:00', '15:00'], '종일권': ['07:00', '23:00'] };
  var ALERT_SOON_DAYS = 3;
  var PIN_KEY = 'gmAdminPin.v1';
  var _memPin = '';

  /* ── PIN 보관 (세션 저장소; 탭을 닫으면 사라짐) ─────────────────────────── */
  function getPin() {
    try { if (typeof sessionStorage !== 'undefined') return sessionStorage.getItem(PIN_KEY) || ''; } catch (e) {}
    return _memPin || '';
  }
  function setPin(p) {
    _memPin = String(p || '');
    try { if (typeof sessionStorage !== 'undefined') sessionStorage.setItem(PIN_KEY, _memPin); } catch (e) {}
  }
  function clearPin() {
    _memPin = '';
    try { if (typeof sessionStorage !== 'undefined') sessionStorage.removeItem(PIN_KEY); } catch (e) {}
  }

  /* ── Supabase RPC ───────────────────────────────────────────────────────── */
  function rpc(name, args) {
    var f = global.fetch || (typeof fetch === 'function' ? fetch : null);
    if (!f) return Promise.reject(new Error('네트워크(fetch)를 사용할 수 없습니다.'));
    return f(SUPABASE_URL + '/rest/v1/rpc/' + name, {
      method: 'POST',
      headers: {
        'apikey': SUPABASE_ANON_KEY,
        'Authorization': 'Bearer ' + SUPABASE_ANON_KEY,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify(args || {})
    }).then(function (res) {
      return res.text().then(function (tx) {
        var data = null;
        try { data = tx ? JSON.parse(tx) : null; } catch (e) { data = null; }
        if (!res.ok) {
          var msg = (data && (data.message || data.hint || data.error)) || ('요청 실패 (' + res.status + ')');
          throw new Error(msg);
        }
        /* v10.33 — 쓰기 RPC가 성공하면 다른 기기·탭에 "바뀜" 방송을 보냅니다. */
        if (!SYNC_READ_RPCS[name] && !(data && data.ok === false)) syncNotify(name);
        return data;
      });
    });
  }

  /* ══════════════════════════════════════════════════════════════════════
   *  실시간 동기화 (v10.33) — Supabase Realtime Broadcast · 채널 realtime:gm-sync
   * ----------------------------------------------------------------------
   *  · 쓰기 RPC(gm_*)가 성공하면 { event:'gm-changed' } 를 방송합니다.
   *  · 다른 탭·기기가 그 방송을 받으면 250ms 디바운스 후 구독자에게 알려
   *    화면이 기존의 조용한 새로고침(refreshSilently / refreshInfo)을 즉시 돌립니다.
   *  · WebSocket 이 막히거나 끊기면 오류 없이 조용히 60초 폴링으로 대체합니다.
   *  · 방송은 데이터를 싣지 않습니다(타임스탬프뿐). 회원 정보는 여전히 RPC 로만 읽습니다.
   * ══════════════════════════════════════════════════════════════════════ */
  var SYNC_TOPIC = 'realtime:gm-sync';
  var SYNC_EVENT = 'gm-changed';
  var SYNC_DEBOUNCE_MS = 250;
  var SYNC_READ_RPCS = {
    gm_get_admin_data: 1, gm_kiosk_info: 1, gm_kiosk_lookup: 1, gm_check_pin: 1,
    gm_membership_history: 1, gm_num_history: 1, gm_day_attendance: 1, gm_export_all: 1,
    gm_auto_extend_preview: 1, gm_refund_preview: 1
  };
  var _syncSubs = [];
  var _syncWs = null;
  var _syncJoined = false;
  var _syncRef = 0;
  var _syncHbTimer = null;
  var _syncRetryTimer = null;
  var _syncRetry = 0;
  var _syncEverJoined = false;
  var _syncFireTimer = null;
  var _syncPending = null;
  var _syncLastAt = 0;
  var _syncLastKind = '';
  var _syncStarted = false;
  var _syncTabId = Math.random().toString(36).slice(2, 10);

  function syncWsUrl() {
    var base = String(SUPABASE_URL || '').replace(/^http/i, 'ws').replace(/\/+$/, '');
    return base + '/realtime/v1/websocket?apikey=' + encodeURIComponent(SUPABASE_ANON_KEY) + '&vsn=1.0.0';
  }
  function syncSend(msg) {
    if (!_syncWs || _syncWs.readyState !== 1) return false;
    try { _syncWs.send(JSON.stringify(msg)); return true; } catch (e) { return false; }
  }
  function syncStopHeartbeat() {
    if (_syncHbTimer) { clearInterval(_syncHbTimer); _syncHbTimer = null; }
  }
  function syncStartHeartbeat() {
    syncStopHeartbeat();
    _syncHbTimer = setInterval(function () {
      if (!_syncJoined) return;
      syncSend({ topic: 'phoenix', event: 'heartbeat', payload: {}, ref: 'hb' + (++_syncRef) });
    }, 25000);
  }
  function syncHidden() {
    return typeof document !== 'undefined' && (document.hidden || (document.visibilityState && document.visibilityState !== 'visible'));
  }
  function syncScheduleReconnect() {
    if (_syncRetryTimer || syncHidden()) return;
    var delay = Math.min(60000, 2000 * Math.pow(2, Math.min(_syncRetry, 5)));
    _syncRetry++;
    _syncRetryTimer = setTimeout(function () { _syncRetryTimer = null; syncConnect(); }, delay);
  }
  function syncConnect() {
    if (typeof WebSocket !== 'function') return;
    if (syncHidden()) return;
    if (_syncWs && (_syncWs.readyState === 0 || _syncWs.readyState === 1)) return;
    try {
      _syncWs = new WebSocket(syncWsUrl());
    } catch (e) {
      _syncWs = null;
      syncScheduleReconnect();
      return;
    }
    var ws = _syncWs;
    ws.onopen = function () {
      if (ws !== _syncWs) return;
      syncSend({ topic: SYNC_TOPIC, event: 'phx_join',
        payload: { config: { broadcast: { ack: false, self: false }, presence: { enabled: false } } },
        ref: 'j' + (++_syncRef) });
    };
    ws.onmessage = function (ev) {
      if (ws !== _syncWs) return;
      var m = null;
      try { m = JSON.parse(ev.data); } catch (e) { return; }
      if (!m || !m.payload) return;
      if (m.topic === SYNC_TOPIC && m.event === 'phx_reply') {
        if (m.payload.status === 'ok') {
          var was = _syncEverJoined;
          _syncJoined = true;
          _syncEverJoined = true;
          _syncRetry = 0;
          syncStartHeartbeat();
          /* 끊겼다 다시 붙었으면 그동안 놓친 변경이 있는지 바로 확인 */
          if (was) syncFire({ ts: Date.now(), reconnect: true });
        } else {
          try { ws.close(); } catch (e) {}
        }
        return;
      }
      if (m.topic === SYNC_TOPIC && m.event === 'broadcast') {
        if (m.payload.event === SYNC_EVENT) syncFire(m.payload.payload || {});
        return;
      }
      if (m.event === 'phx_error' || m.event === 'phx_close') {
        _syncJoined = false;
        try { ws.close(); } catch (e) {}
      }
    };
    ws.onerror = function () { /* 조용히 무시 — onclose 가 재연결을 맡습니다 */ };
    ws.onclose = function () {
      if (ws !== _syncWs) return;
      _syncJoined = false;
      syncStopHeartbeat();
      _syncWs = null;
      syncScheduleReconnect();
    };
  }
  function syncWake() {
    if (syncHidden()) return;
    if (_syncJoined) return;
    if (_syncRetryTimer) { clearTimeout(_syncRetryTimer); _syncRetryTimer = null; }
    if (_syncWs && (_syncWs.readyState === 0 || _syncWs.readyState === 1)) return;
    syncConnect();
  }
  function syncFire(info) {
    _syncPending = info || {};
    if (_syncFireTimer) return;
    _syncFireTimer = setTimeout(function () {
      _syncFireTimer = null;
      var evt = { ts: Date.now(), info: _syncPending || {} };
      _syncLastAt = evt.ts;
      for (var i = 0; i < _syncSubs.length; i++) {
        try { _syncSubs[i](evt); } catch (e) {}
      }
    }, SYNC_DEBOUNCE_MS);
  }
  function syncNotify(rpcName) {
    var msg = { ts: Date.now(), by: _syncTabId, rpc: String(rpcName || ''), v: 1033 };
    _syncLastKind = 'send';
    if (_syncJoined && syncSend({ topic: SYNC_TOPIC, event: 'broadcast',
      payload: { type: 'broadcast', event: SYNC_EVENT, payload: msg }, ref: 'b' + (++_syncRef) })) return;
    /* 소켓이 아직 없거나 끊긴 사이의 쓰기 — REST 방송으로 대신 알립니다(실패해도 조용히 무시) */
    try {
      var f = global.fetch || (typeof fetch === 'function' ? fetch : null);
      if (!f) return;
      var p = f(SUPABASE_URL + '/realtime/v1/api/broadcast', {
        method: 'POST', keepalive: true,
        headers: { 'apikey': SUPABASE_ANON_KEY, 'Authorization': 'Bearer ' + SUPABASE_ANON_KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ messages: [{ topic: 'gm-sync', event: SYNC_EVENT, payload: msg }] })
      });
      if (p && p.catch) p.catch(function () {});
    } catch (e) {}
  }
  function syncSubscribe(cb) {
    if (typeof cb !== 'function') return function () {};
    _syncSubs.push(cb);
    return function () {
      var i = _syncSubs.indexOf(cb);
      if (i >= 0) _syncSubs.splice(i, 1);
    };
  }
  function syncStart() {
    if (_syncStarted) return;
    _syncStarted = true;
    if (typeof document !== 'undefined' && document.addEventListener) {
      document.addEventListener('visibilitychange', function () { if (!document.hidden) syncWake(); });
    }
    if (typeof window !== 'undefined' && window.addEventListener) {
      window.addEventListener('focus', function () { syncWake(); });
      window.addEventListener('online', function () { syncWake(); });
    }
    syncConnect();
  }
  function syncStatus() {
    return {
      started: _syncStarted, joined: _syncJoined, socket: _syncWs ? _syncWs.readyState : -1,
      retry: _syncRetry, everJoined: _syncEverJoined, subs: _syncSubs.length,
      lastAt: _syncLastAt, lastKind: _syncLastKind, tabId: _syncTabId,
      topic: SYNC_TOPIC, event: SYNC_EVENT, debounceMs: SYNC_DEBOUNCE_MS
    };
  }
  /* 브라우저에서만 자동 시작 (WebSocket 없는 시험 환경은 그대로 대체 폴링) */
  if (typeof document !== 'undefined' && typeof WebSocket === 'function') syncStart();

  /* ══════════════════════════════════════════════════════════════════════
   *  뷰 계산 — Code.gs v10.19 의 view 함수들을 그대로 옮겼습니다.
   * ══════════════════════════════════════════════════════════════════════ */
  function pad2(n) { return (n < 10 ? '0' : '') + n; }
  function cellStr(v) {
    if (v === null || v === undefined) return '';
    return String(v);
  }
  function toDate(s) {
    var t = String(s || '').replace(/[^0-9]/g, '');
    if (t.length < 8) return null;
    var d = new Date(Number(t.substr(0, 4)), Number(t.substr(4, 2)) - 1, Number(t.substr(6, 2)));
    return isNaN(d.getTime()) ? null : d;
  }
  function fmtDate(d) {
    return d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
  }
  function addDays(s, n) {
    var d = toDate(s);
    if (!d) return '';
    d.setDate(d.getDate() + n);
    return fmtDate(d);
  }
  function diffDays(a, b) {
    var da = toDate(a), db = toDate(b);
    if (!da || !db) return null;
    return Math.round((db.getTime() - da.getTime()) / 86400000);
  }
  function num(v) {
    if (v === '' || v === null || v === undefined) return 0;
    var n = Number(String(v).replace(/[^0-9.-]/g, ''));
    return isNaN(n) ? 0 : n;
  }
  function accessKindOf(start, end) {
    var s = cellStr(start), e = cellStr(end);
    if (!s || !e) return '';
    for (var k in ACCESS_WINDOWS) {
      if (ACCESS_WINDOWS[k][0] === s && ACCESS_WINDOWS[k][1] === e) return k;
    }
    return '';
  }
  function lockerFloorByNo(no) {
    var n = num(no);
    if (n < 1 || n > 228) return '';
    if (n <= 106) return (n % 2 === 1) ? '상단' : '하단';
    if (n <= 117) return '하단';
    if (n <= 153) return (n % 2 === 0) ? '상단' : '하단';
    if (n <= 160) return '하단';
    if (n <= 224) return (n % 2 === 1) ? '상단' : '하단';
    return '하단';
  }
  function holdUsed(row) {
    var days = num(row['홀딩일수']);
    var cnt = num(row['홀딩횟수']);
    if (days <= 0 && !cellStr(row['홀딩시작일'])) return 0;
    return cnt > 0 ? cnt : 1;
  }

  /* ── DB 원본 행(영문) → 기존 시트 한글 키 행 ─────────────────────────── */
  function kMember(r) {
    return { '회원ID': r.id, '회원번호': r.no, '이름': r.name, '성별': r.gender, '생년월일': r.birth,
      '연락처': r.phone, '담당강사': r.teacher, '회원그룹': r.group_name, '가입일': r.join_date,
      '포인트': r.point, '메모': r.memo, '주소': r.address };
  }
  function kMembership(r) {
    return { '수강권ID': r.id, '회원ID': r.member_id, '가격행ID': r.price_id, '상품ID': r.product_id,
      '수강명': r.name, '분류': r.category, '시작일': r.start_date, '종료일': r.end_date, '개월': r.months,
      '총회수': r.total_count, '잔여회수': r.remain_count, '횟수제': r.count_based, '금액': r.amount,
      '미납액': r.unpaid, '등록구분': r.reg_type, '등록일': r.reg_date, '상태': r.status,
      '홀딩시작일': r.hold_start, '홀딩일수': r.hold_days, '홀딩횟수': r.hold_count, '메모': r.memo,
      '연기종료일': r.extend_end, '연기사유': r.extend_reason, '연기이력': r.extend_history,
      '원래종료일': r.original_end };
  }
  function kProduct(r) {
    return { '상품ID': r.id, '분류상위': r.cat_top, '분류하위': r.cat_sub, '상품명': r.name,
      '기간사용': r.period_use, '횟수사용': r.session_use, '요일제한': r.weekday_limit,
      '출석시작': r.attend_start, '출석종료': r.attend_end, '일일입실제한': r.daily_limit,
      '예약사용': r.booking_use, '사용여부': r.active_yn, '설명': r.descr };
  }
  function kPrice(r) {
    return { '가격행ID': r.id, '상품ID': r.product_id, '수강명': r.name, '개월': r.months,
      '총회수': r.total_count, '결제포인트': r.pay_point, '출석포인트': r.attend_point,
      '현금가': r.cash, '카드가': r.card };
  }
  function kLocker(r) {
    return { '락커번호': r.no, '그룹': r.group_name, '구역': r.zone, '층': r.floor,
      '타입': r.type, '구분': r.gubun, '위치': r.location };
  }
  function kLockerAssign(r) {
    return { '배정ID': r.id, '락커번호': r.locker_no, '회원ID': r.member_id, '슬롯': r.slot,
      '시작일': r.start_date, '종료일': r.end_date, '메모': r.memo, '비번': r.pin,
      '상태': r.status, '반납일': r.return_date };
  }
  function kAttendance(r) {
    return { '__row': r.id, '일시': r.at, '날짜': r.date, '회원ID': r.member_id, '회원명': r.member_name,
      '수강권ID': r.membership_id, '수강명': r.membership_name, '처리결과': r.result, '잔여회수': r.remain,
      '락커': r.locker, '퇴실시각': r.exit_at, '강사': r.teacher, '예약시간': r.reserved_time, '메모': r.memo };
  }
  /* v10.30 — 예전에 저장된 '락커 후지정 (N개월)' 매출 이름을 일반 락커 형식 '락커 골프 <상단|하단> N개월'로 맞춥니다. */
  function normSaleName(kind, product, memo) {
    if (kind !== '락커') return product;
    var m = String(product || '').match(/^락커\s*후지정\s*\((\d+)\s*개월\)$/);
    if (!m) return product;
    var fl = /하단/.test(String(memo || '')) ? '하단' : '상단';
    return '락커 골프 ' + fl + ' ' + m[1] + '개월';
  }
  function kSale(r) {
    var kind0 = r.kind;
    return { '__row': r.id, '일시': r.at, '날짜': r.date, '회원ID': r.member_id, '회원명': r.member_name,
      '수강명': normSaleName(kind0, r.membership_name, r.memo), '구분': kind0, '결제수단': r.method, '금액': r.amount,
      '할인': r.discount, '미수': r.unpaid, '메모': r.memo, '강사': r.teacher, '취소일시': r.cancel_at,
      '취소사유': r.cancel_reason, '카드금액': r.card_amount, '현금금액': r.cash_amount, '기간': r.period || '' };
  }
  function kCash(r) {
    return { '__row': r.id, '일시': r.at, '날짜': r.date, '구분': r.kind, '항목': r.item,
      '금액': r.amount, '결제방법': r.method, '메모': r.memo };
  }
  function kAlert(r) {
    return { '알림ID': r.id, '일시': r.at, '날짜': r.date, '종류': r.kind, '수준': r.level,
      '회원ID': r.member_id, '회원명': r.member_name, '수강권ID': r.membership_id, '내용': r.text,
      '확인여부': r.read_yn, '확인일시': r.read_at };
  }
  function kExtend(r) {
    return { '연장ID': r.id, '일시': r.at, '날짜': r.date, '대상': r.target, '대상설명': r.target_desc,
      '일수': r.days, '수강건수': r.ms_count, '락커건수': r.locker_count, '작업자': r.actor,
      '사유': r.reason, '상세': r.detail };
  }

  /* ── Code.gs view 함수들 ─────────────────────────────────────────────── */
  function priceView(r) {
    return {
      id: cellStr(r['가격행ID']), productId: cellStr(r['상품ID']), name: cellStr(r['수강명']),
      months: num(r['개월']), sessions: num(r['총회수']), point: num(r['결제포인트']),
      attPoint: num(r['출석포인트']), cash: num(r['현금가']), card: num(r['카드가']),
      price: num(r['현금가']) || num(r['카드가'])
    };
  }
  function productView(p, priceRows) {
    var prices = [];
    for (var i = 0; i < priceRows.length; i++) {
      if (cellStr(priceRows[i]['상품ID']) === cellStr(p['상품ID'])) prices.push(priceView(priceRows[i]));
    }
    return {
      id: cellStr(p['상품ID']), top: cellStr(p['분류상위']) || 'LPGA', sub: cellStr(p['분류하위']) || 'GDR',
      name: cellStr(p['상품명']), periodUse: cellStr(p['기간사용']) !== 'N',
      sessionUse: cellStr(p['횟수사용']) === 'Y', weekdayLimit: cellStr(p['요일제한']),
      windowStart: cellStr(p['출석시작']), windowEnd: cellStr(p['출석종료']),
      windowKind: accessKindOf(p['출석시작'], p['출석종료']),
      dailyLimit: num(p['일일입실제한']) || 1, reserveUse: cellStr(p['예약사용']),
      active: cellStr(p['사용여부']) !== '미사용', desc: cellStr(p['설명']),
      hasPrices: prices.length > 0, priceCount: prices.length, prices: prices
    };
  }
  function membershipView(r, today, prodMap) {
    today = today || '';
    var prod = prodMap ? prodMap[cellStr(r['상품ID'])] : null;
    var sessionBased = cellStr(r['횟수제']) === 'Y';
    var start = cellStr(r['시작일']);
    var end = cellStr(r['종료일']);
    var left = end ? diffDays(today, end) : null;
    var total = num(r['총회수']);
    var remain = num(r['잔여회수']);
    var unpaid = num(r['미납액']);
    var holdStart = cellStr(r['홀딩시작일']);
    var holdEnd = cellStr(r['연기종료일']);
    var holdMemo = cellStr(r['연기사유']);
    var holdActive = !!holdStart && holdStart <= today;
    var holdPlanned = 0;
    if (holdStart && holdEnd) {
      var holdGap = diffDays(holdStart, holdEnd);
      if (holdGap !== null && holdGap >= 0) holdPlanned = holdGap + 1;
    }
    var stored = cellStr(r['상태']);
    var status;
    if (stored === '환불') status = '환불';
    else if (stored === '양도' || stored === '양도완료') status = '양도';
    else if (holdActive) status = '연기';
    else if (unpaid > 0) status = '미납';
    else if (left !== null && left < 0) status = '만료';
    else if (sessionBased && remain <= 0) status = '만료';
    else if (sessionBased && remain <= 2) status = '만기예정';
    else if (left !== null && left <= 7) status = '만기예정';
    else status = '유효';
    return {
      id: cellStr(r['수강권ID']), memberId: cellStr(r['회원ID']), productId: cellStr(r['상품ID']),
      priceId: cellStr(r['가격행ID']), name: cellStr(r['수강명']), category: cellStr(r['분류']),
      start: start, end: end, months: num(r['개월']), total: total, remain: remain,
      sessionBased: sessionBased, paid: num(r['금액']), unpaid: unpaid,
      regType: cellStr(r['등록구분']) || '신규', regDate: cellStr(r['등록일']) || start,
      status: status, holdStart: holdStart, holdEnd: holdEnd, holdMemo: holdMemo,
      holdPlanned: holdPlanned, holdActive: holdActive,
      holdStatus: holdStart ? (holdActive ? '연기' : '예정') : '',
      holdHistory: cellStr(r['연기이력']), holdDays: num(r['홀딩일수']),
      holdCount: holdUsed(r), holdCountRaw: num(r['홀딩횟수']), origEnd: cellStr(r['원래종료일']),
      daysLeft: left, memo: cellStr(r['메모']),
      windowStart: prod ? cellStr(prod['출석시작']) : '',
      windowEnd: prod ? cellStr(prod['출석종료']) : '',
      windowKind: prod ? accessKindOf(prod['출석시작'], prod['출석종료']) : '',
      dailyLimit: prod ? (num(prod['일일입실제한']) || 1) : 1,
      window: (prod && cellStr(prod['출석시작'])) ? (cellStr(prod['출석시작']) + '~' + cellStr(prod['출석종료'])) : '종일'
    };
  }
  function membershipSortKey(ms) {
    var order = { '미납': 0, '연기': 1, '유효': 2, '만기예정': 3, '만료': 4, '환불': 5, '양도': 6 };
    return order[ms.status] === undefined ? 9 : order[ms.status];
  }
  function memberView(m, memberships, lockers, pending) {
    var list = memberships || [];
    var unpaid = 0, activeCount = 0, daysLeft = null;
    var flags = {};
    for (var i = 0; i < list.length; i++) {
      unpaid += list[i].unpaid;
      flags[list[i].status] = true;
      if (list[i].status === '유효' || list[i].status === '만기예정') {
        activeCount++;
        if (list[i].daysLeft !== null && (daysLeft === null || list[i].daysLeft > daysLeft)) daysLeft = list[i].daysLeft;
      }
    }
    var status;
    if (!list.length) status = '수강권없음';
    else if (flags['미납']) status = '미납';
    else if (flags['유효']) status = '유효';
    else if (flags['만기예정']) status = '만기예정';
    else if (flags['연기']) status = '연기';
    else if (flags['환불']) status = '환불';
    else if (flags['양도']) status = '양도';
    else status = '만료';
    var lockerNos = [];
    for (var j = 0; j < (lockers || []).length; j++) lockerNos.push(lockers[j]);
    return {
      id: cellStr(m['회원ID']), no: cellStr(m['회원번호']), name: cellStr(m['이름']),
      gender: cellStr(m['성별']), birth: cellStr(m['생년월일']), phone: cellStr(m['연락처']),
      teacher: cellStr(m['담당강사']), group: cellStr(m['회원그룹']) || '정기회원',
      joinDate: cellStr(m['가입일']), point: num(m['포인트']), memo: cellStr(m['메모']),
      address: cellStr(m['주소']), memberships: list, lockers: lockerNos, status: status,
      pendingLockers: pending || [],
      unpaid: unpaid, activeCount: activeCount, daysLeft: daysLeft
    };
  }
  function memberLockerNos(memberId, laRows) {
    var out = [];
    for (var i = 0; i < laRows.length; i++) {
      if (cellStr(laRows[i]['회원ID']) === String(memberId) && cellStr(laRows[i]['상태']) === '사용') {
        out.push(num(laRows[i]['락커번호']));
      }
    }
    out.sort(function (a, b) { return a - b; });
    return out;
  }
  function lockerRate(floor, settings) {
    return floor === '하단' ? num(settings['하단락커요금'] || 15000) : num(settings['상단락커요금'] || 10000);
  }
  function lockerViews(today, settings, rows) {
    var base = rows.lockers;
    var assignMap = {};
    for (var a = 0; a < rows.lockerAssign.length; a++) {
      if (cellStr(rows.lockerAssign[a]['상태']) === '사용') assignMap[num(rows.lockerAssign[a]['락커번호'])] = rows.lockerAssign[a];
    }
    var nameById = {}, noById = {};
    for (var i = 0; i < rows.members.length; i++) {
      var mid = cellStr(rows.members[i]['회원ID']);
      nameById[mid] = cellStr(rows.members[i]['이름']);
      noById[mid] = cellStr(rows.members[i]['회원번호']);
    }
    var out = [];
    for (var j = 0; j < base.length; j++) {
      var b = base[j];
      var no = num(b['락커번호']);
      var asg = assignMap[no];
      var floor = lockerFloorByNo(no) || cellStr(b['층']) || '상단';
      var state = '빈락커';
      var memberId = '', name = '', start = '', end = '', memo = '', pin = '', slot = 0, assignId = '';
      var left = null;
      if (asg) {
        memberId = cellStr(asg['회원ID']);
        name = nameById[memberId] || '';
        start = cellStr(asg['시작일']);
        end = cellStr(asg['종료일']);
        memo = cellStr(asg['메모']);
        pin = cellStr(asg['비번']);
        slot = num(asg['슬롯']);
        assignId = cellStr(asg['배정ID']);
        left = end ? diffDays(today, end) : null;
        state = (left !== null && left < 0) ? '만료' : ((left !== null && left <= 7) ? '만기임박' : '사용중');
      }
      out.push({
        no: no, group: cellStr(b['그룹']), zone: cellStr(b['구역']), floor: floor,
        type: cellStr(b['타입']) || '락커 1', gubun: cellStr(b['구분']) || '통합',
        location: cellStr(b['위치']), rate: lockerRate(floor, settings), state: state,
        memberId: memberId, name: name, memberNo: noById[memberId] || '', start: start, end: end,
        daysLeft: left, memo: memo, pin: pin, slot: slot, assignId: assignId
      });
    }
    out.sort(function (x, y) { return x.no - y.no; });
    return out;
  }
  function lockerZones(lockers) {
    var order = [], map = {};
    for (var i = 0; i < lockers.length; i++) {
      var l = lockers[i];
      var key = l.group + '|' + l.zone;
      if (!map[key]) {
        map[key] = { group: l.group, zone: l.zone, from: l.no, to: l.no, total: 0, used: 0, expired: 0, soon: 0, free: 0 };
        order.push(key);
      }
      var z = map[key];
      z.total++;
      if (l.no < z.from) z.from = l.no;
      if (l.no > z.to) z.to = l.no;
      if (l.state === '빈락커') z.free++;
      else {
        z.used++;
        if (l.state === '만료') z.expired++;
        if (l.state === '만기임박') z.soon++;
      }
    }
    var out = [];
    for (var j = 0; j < order.length; j++) out.push(map[order[j]]);
    return out;
  }
  function teacherList(settings) {
    var raw = settings ? settings['강사목록'] : '';
    var list = [];
    var txt = String(raw === null || raw === undefined ? '' : raw).replace(/^\s+|\s+$/g, '');
    var arr = null;
    if (txt && txt.charAt(0) === '[') { try { arr = JSON.parse(txt); } catch (e) { arr = null; } }
    if (!arr) arr = txt ? txt.split(/[,\n;|]/) : [];
    for (var i = 0; i < arr.length; i++) {
      var n = String(arr[i] === null || arr[i] === undefined ? '' : arr[i]).replace(/\s+/g, ' ').replace(/^\s+|\s+$/g, '');
      if (!n) continue;
      if (list.indexOf(n) < 0) list.push(n);
    }
    if (!list.length) list = TEACHERS_DEFAULT.slice(0);
    return list;
  }
  function teacherStats(teachers, memberRows, saleList) {
    var out = [], map = {};
    function add(name, listed) {
      var key = String(name === null || name === undefined ? '' : name);
      if (!key) return null;
      if (!map[key]) {
        map[key] = { name: key, memberCount: 0, salesCount: 0, salesAmount: 0, listed: !!listed };
        out.push(map[key]);
      }
      return map[key];
    }
    for (var i = 0; i < teachers.length; i++) add(teachers[i], true);
    for (var k = 0; k < memberRows.length; k++) {
      var st = add(cellStr(memberRows[k]['담당강사']), false);
      if (st) st.memberCount++;
    }
    for (var s = 0; s < (saleList || []).length; s++) {
      var x = saleList[s];
      if (x.canceled) continue;
      var t = add(x.teacher, false);
      if (t) { t.salesCount++; t.salesAmount += x.amount; }
    }
    return out;
  }
  function attendanceView(r) {
    return {
      at: cellStr(r['일시']), date: cellStr(r['날짜']), memberId: cellStr(r['회원ID']),
      name: cellStr(r['회원명']), membershipId: cellStr(r['수강권ID']), product: cellStr(r['수강명']),
      result: cellStr(r['처리결과']), remain: num(r['잔여회수']), locker: cellStr(r['락커']),
      exitAt: cellStr(r['퇴실시각']), teacher: cellStr(r['강사']), plan: cellStr(r['예약시간']),
      memo: cellStr(r['메모']), row: r['__row'], key: cellStr(r['일시']) + '|' + cellStr(r['회원ID'])
    };
  }
  function attendanceAll(rows) {
    var out = [];
    for (var i = 0; i < rows.length; i++) out.push(attendanceView(rows[i]));
    out.sort(function (x, y) { return x.at < y.at ? 1 : (x.at > y.at ? -1 : 0); });
    return out;
  }
  function isCheckinResult(result) {
    var r = String(result === undefined || result === null ? '' : result);
    return r === '정상' || r === '재입실' || r === '관리자출석' || r === '레슨';
  }
  /* v10.25 — 오늘 출석은 기록 줄 수가 아니라 '출석한 고유 회원 수' (1일 1명=1).
     같은 회원이 이용권+레슨으로 2줄 출석해도 1로 셉니다. 회원ID가 빈 줄은 각각 1로 셉니다. */
  function checkinMemberCount(rows) {
    if (!rows || !rows.length) return 0;
    var seen = {}, n = 0;
    for (var i = 0; i < rows.length; i++) {
      var a = rows[i];
      var mid = cellStr(a && (a.memberId !== undefined ? a.memberId : a['회원ID']));
      if (!mid) { n++; continue; }
      if (seen[mid]) continue;
      seen[mid] = true; n++;
    }
    return n;
  }
  function isVisitResult(r) {
    var v = cellStr(r['처리결과']);
    return v === '정상' || v === '재입실' || v === '관리자출석' || v === '레슨';
  }
  function visitors(att, today) {
    var seen = {}, out = [];
    for (var i = 0; i < att.length; i++) {
      var a = att[i];
      if (a.date !== today) continue;
      if (a.exitAt) continue;
      if (!isCheckinResult(a.result)) continue;
      if (seen[a.memberId]) continue;
      seen[a.memberId] = true;
      out.push(a);
    }
    return out;
  }
  function recentAttendance(att, today, days) {
    var from = addDays(today, -(days - 1));
    var out = [];
    for (var i = 0; i < att.length; i++) {
      if (att[i].date >= from && att[i].date <= today) out.push(att[i]);
    }
    return out;
  }
  function saleSplit(x) {
    if (!x) return { card: 0, cash: 0, unpaid: 0 };
    var method = (x.method !== undefined) ? String(x.method) : cellStr(x['결제수단']);
    var amount = (x.amount !== undefined) ? num(x.amount) : num(x['금액']);
    var cardRaw = (x.cardAmount !== undefined) ? x.cardAmount : x['카드금액'];
    var cashRaw = (x.cashAmount !== undefined) ? x.cashAmount : x['현금금액'];
    var unpaidRaw = (x.unpaid !== undefined) ? x.unpaid : x['미수'];
    var card = num(cardRaw);
    var cash = num(cashRaw);
    var unpaid = num(unpaidRaw);
    if (!card && !cash) {
      if (method === '카드') card = amount;
      else if (method === '현금') cash = amount;
    }
    if (!unpaid && method === '미납') unpaid = amount;
    return { card: card, cash: cash, unpaid: unpaid };
  }
  function saleView(r) {
    var kind = cellStr(r['구분']);
    var memoStr = cellStr(r['메모']);
    var product = normSaleName(kind, cellStr(r['수강명']), memoStr);
    var amount = num(r['금액']);
    var view = {
      at: cellStr(r['일시']), date: cellStr(r['날짜']), memberId: cellStr(r['회원ID']),
      name: cellStr(r['회원명']), product: product, label: product, kind: kind,
      method: cellStr(r['결제수단']), amount: amount, discount: num(r['할인']), unpaid: num(r['미수']),
      memo: memoStr, teacher: cellStr(r['강사']), period: cellStr(r['기간']), canceled: !!cellStr(r['취소일시']),
      cancelAt: cellStr(r['취소일시']), cancelMemo: cellStr(r['취소사유']), __row: r['__row']
    };
    var sp = saleSplit(r);
    view.cardAmount = sp.card;
    view.cashAmount = sp.cash;
    view.unpaidAmount = sp.unpaid;
    view.complex = (view.method === '카드+현금' || (sp.card > 0 && sp.cash > 0));
    return view;
  }
  function salesView(rows, mon) {
    var list = [];
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i];
      var date = cellStr(r['날짜']);
      if (mon && date.substr(0, 7) !== mon) continue;
      list.push(saleView(r));
    }
    list.sort(function (x, y) { return x.at < y.at ? 1 : (x.at > y.at ? -1 : 0); });
    return list;
  }
  function salesSummary(list) {
    var s = { total: 0, cash: 0, card: 0, unpaid: 0, refund: 0, discount: 0, count: 0, newCount: 0,
      reCount: 0, lockerAmount: 0, canceledCount: 0, canceledAmount: 0, complexCount: 0, complexAmount: 0, byDay: [] };
    var dayMap = {}, dayOrder = [];
    for (var i = 0; i < list.length; i++) {
      var x = list[i];
      if (x.canceled) { s.canceledCount++; s.canceledAmount += x.amount; continue; }
      if (x.kind === '환불') { s.refund += x.amount; }
      else {
        var sp = saleSplit(x);
        s.total += x.amount; s.discount += x.discount; s.cash += sp.cash; s.card += sp.card; s.unpaid += sp.unpaid;
        if (x.complex) { s.complexCount++; s.complexAmount += x.amount; }
        if (x.kind === '락커') s.lockerAmount += x.amount;
        var key = x.date;
        if (!dayMap[key]) { dayMap[key] = 0; dayOrder.push(key); }
        dayMap[key] += x.amount;
      }
      s.count++;
      if (x.kind === '신규') s.newCount++;
      if (x.kind === '재등록') s.reCount++;
    }
    dayOrder.sort();
    for (var j = 0; j < dayOrder.length; j++) s.byDay.push({ date: dayOrder[j], amount: dayMap[dayOrder[j]] });
    return s;
  }
  function cashView(rows, mon) {
    var list = [];
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i];
      var date = cellStr(r['날짜']);
      if (mon && date.substr(0, 7) !== mon) continue;
      list.push({ at: cellStr(r['일시']), date: date, kind: cellStr(r['구분']) || '지출',
        item: cellStr(r['항목']), amount: num(r['금액']), method: cellStr(r['결제방법']), memo: cellStr(r['메모']) });
    }
    list.sort(function (x, y) { return x.at < y.at ? 1 : (x.at > y.at ? -1 : 0); });
    var income = 0, expense = 0;
    for (var j = 0; j < list.length; j++) {
      if (list[j].kind === '수입') income += list[j].amount;
      else expense += list[j].amount;
    }
    return { rows: list, summary: { income: income, expense: expense, net: income - expense, count: list.length } };
  }
  function dashboardOf(members, memberships, today, mon, todayAtt) {
    var d = {
      memberTotal: members.length, memberActive: 0, memberSoon: 0, memberExpired: 0,
      memberUnpaid: 0, memberHold: 0, memberRefund: 0, memberNoMembership: 0,
      msTotal: 0, msNew: 0, msRe: 0, msSoon: 0, msUnpaid: 0, msRefund: 0, msHold: 0,
      msActive: 0, msExpired: 0, unpaidAmount: 0, todayVisitors: 0,
      todayCheckins: checkinMemberCount(todayAtt), lockerTotal: 0, lockerUsed: 0, lockerFree: 0
    };
    var i;
    for (i = 0; i < members.length; i++) {
      var m = members[i];
      if (m.status === '유효') d.memberActive++;
      else if (m.status === '만기예정') d.memberSoon++;
      else if (m.status === '만료') d.memberExpired++;
      else if (m.status === '미납') d.memberUnpaid++;
      else if (m.status === '연기') d.memberHold++;
      else if (m.status === '환불') d.memberRefund++;
      else if (m.status === '수강권없음') d.memberNoMembership++;
      d.unpaidAmount += m.unpaid;
    }
    for (i = 0; i < memberships.length; i++) {
      var x = memberships[i];
      if (String((x && x.memo) || '').indexOf('결합상품 분리') >= 0) continue;
      d.msTotal++;
      if (x.status === '만기예정') d.msSoon++;
      else if (x.status === '미납') d.msUnpaid++;
      else if (x.status === '환불') d.msRefund++;
      else if (x.status === '연기') d.msHold++;
      else if (x.status === '만료') d.msExpired++;
      else if (x.status === '유효') d.msActive++;
      var reg = String(x.regDate || '');
      if (reg.substr(0, 7) === mon) {
        if (x.regType === '재등록') d.msRe++;
        else d.msNew++;
      }
    }
    return d;
  }

  var LESSON_KINDS = ['일반', '개인레슨', 'OT', '보강', '노쇼', '관리자출석', '기타'];
  function lessonKindOf(memo) {
    var m = String(memo === null || memo === undefined ? '' : memo).replace(/\s+/g, '');
    if (!m) return '일반';
    if (m.indexOf('노쇼') >= 0) return '노쇼';
    if (m.indexOf('보강') >= 0) return '보강';
    if (m.indexOf('OT') >= 0) return 'OT';
    if (m.indexOf('관리자출석') >= 0) return '관리자출석';
    if (m.indexOf('개인레슨') >= 0) return '개인레슨';
    return '기타';
  }
  function isLessonLedgerRow(r) {
    var v = cellStr(r['처리결과']);
    return v === '레슨예약' || v === '레슨';
  }
  function lessonLedgerView(r, teacherOf, nameOf) {
    var date = cellStr(r['날짜']);
    if (!date) date = cellStr(r['일시']).substr(0, 10);
    var at = cellStr(r['일시']);
    var out = cellStr(r['퇴실시각']);
    if (out.length > 8) out = out.substr(11, 5);
    var mid = cellStr(r['회원ID']);
    var memo = cellStr(r['메모']);
    var result = cellStr(r['처리결과']);
    var attended = (result === '레슨');
    return {
      row: r['__row'], date: date, plan: cellStr(r['예약시간']),
      visit: attended && at.length >= 16 ? at.substr(11, 5) : '', outTime: out,
      memberId: mid, name: cellStr(r['회원명']) || nameOf[mid] || mid,
      membershipId: cellStr(r['수강권ID']), product: cellStr(r['수강명']),
      teacher: cellStr(r['강사']) || teacherOf[mid] || '미지정', remain: num(r['잔여회수']),
      result: result, attended: attended, memo: memo, kind: lessonKindOf(memo)
    };
  }
  function blankLessonStat(name, listed) {
    var o = { name: name, listed: !!listed, total: 0, done: 0, booked: 0, counts: {}, days: 0, members: 0, byDay: [], dayMap: {}, memberIds: {} };
    for (var k = 0; k < LESSON_KINDS.length; k++) o.counts[LESSON_KINDS[k]] = 0;
    return o;
  }
  function addLessonToStat(o, row) {
    if (!o) return;
    o.total++;
    if (row.attended) o.done++; else o.booked++;
    if (o.counts[row.kind] === undefined) o.counts[row.kind] = 0;
    o.counts[row.kind]++;
    if (!o.dayMap[row.date]) { o.dayMap[row.date] = 0; o.byDay.push(row.date); }
    o.dayMap[row.date]++;
    if (row.memberId && !o.memberIds[row.memberId]) { o.memberIds[row.memberId] = true; o.members++; }
  }
  function lessonStatView(o) {
    var days = o.byDay.slice(0); days.sort();
    var list = [];
    for (var i = 0; i < days.length; i++) list.push({ date: days[i], count: o.dayMap[days[i]] });
    return { name: o.name, listed: o.listed, total: o.total, done: o.done, booked: o.booked,
      counts: o.counts, days: days.length, members: o.members, byDay: list };
  }
  function lessonStatus(mon, settings, attRows, today) {
    today = today || '';
    var month = String(mon || today.substr(0, 7)).substr(0, 7);
    var listed = teacherList(settings);
    var memberRows = attRows.memberRows || [];
    var allRows = attRows.lessonRows || [];
    var teacherOf = {}, nameOf = {};
    for (var i = 0; i < memberRows.length; i++) {
      var mid = cellStr(memberRows[i]['회원ID']);
      teacherOf[mid] = cellStr(memberRows[i]['담당강사']);
      nameOf[mid] = cellStr(memberRows[i]['이름']);
    }
    var rows = [];
    for (var r = 0; r < allRows.length; r++) {
      if (!isLessonLedgerRow(allRows[r])) continue;
      var v = lessonLedgerView(allRows[r], teacherOf, nameOf);
      if (v.date.substr(0, 7) !== month) continue;
      rows.push(v);
    }
    rows.sort(function (a, b) {
      if (a.date !== b.date) return a.date < b.date ? -1 : 1;
      var x = a.plan || a.visit, y = b.plan || b.visit;
      if (x !== y) return x < y ? -1 : 1;
      return a.row - b.row;
    });
    var names = [], seen = {};
    for (var t = 0; t < listed.length; t++) { if (!listed[t] || seen[listed[t]]) continue; seen[listed[t]] = true; names.push(listed[t]); }
    var extra = [];
    for (var j = 0; j < rows.length; j++) {
      var tn = rows[j].teacher;
      if (!tn || seen[tn]) continue;
      seen[tn] = true; extra.push(tn);
    }
    extra.sort();
    for (var e = 0; e < extra.length; e++) names.push(extra[e]);
    var listedOf = {};
    for (var l = 0; l < listed.length; l++) listedOf[listed[l]] = true;
    var all = blankLessonStat('전체', true);
    var byTeacher = {};
    for (var n = 0; n < names.length; n++) byTeacher[names[n]] = blankLessonStat(names[n], !!listedOf[names[n]]);
    for (var k2 = 0; k2 < rows.length; k2++) {
      addLessonToStat(all, rows[k2]);
      addLessonToStat(byTeacher[rows[k2].teacher], rows[k2]);
    }
    var order = [];
    for (var o = 0; o < names.length; o++) order.push({ name: names[o], idx: o, total: byTeacher[names[o]].total });
    order.sort(function (a, b) { if (b.total !== a.total) return b.total - a.total; return a.idx - b.idx; });
    var stats = [];
    for (var s = 0; s < order.length; s++) stats.push(lessonStatView(byTeacher[order[s].name]));
    var allView = lessonStatView(all);
    return { month: month, today: today, kinds: LESSON_KINDS, teachers: names, teacherStats: stats,
      rows: rows, total: allView.total, done: allView.done, booked: allView.booked, counts: allView.counts,
      days: allView.days, members: allView.members, byDay: allView.byDay };
  }

  function alertView(r) {
    return { id: cellStr(r['알림ID']), at: cellStr(r['일시']), date: cellStr(r['날짜']), kind: cellStr(r['종류']),
      level: cellStr(r['수준']), memberId: cellStr(r['회원ID']), name: cellStr(r['회원명']),
      membershipId: cellStr(r['수강권ID']), text: cellStr(r['내용']), read: cellStr(r['확인여부']) === '확인',
      readAt: cellStr(r['확인일시']) };
  }
  function extendLogViews(rows, limit) {
    var list = [];
    for (var i = 0; i < rows.length; i++) {
      list.push({ id: cellStr(rows[i]['연장ID']), at: cellStr(rows[i]['일시']), date: cellStr(rows[i]['날짜']),
        target: cellStr(rows[i]['대상']), targetDesc: cellStr(rows[i]['대상설명']), days: num(rows[i]['일수']),
        msCount: num(rows[i]['수강건수']), lockerCount: num(rows[i]['락커건수']), worker: cellStr(rows[i]['작업자']),
        memo: cellStr(rows[i]['사유']), detail: cellStr(rows[i]['상세']) });
    }
    list.sort(function (a, b) { return a.at < b.at ? 1 : (a.at > b.at ? -1 : 0); });
    var n = num(limit) || 20;
    return list.slice(0, n);
  }

  /* ── getAdminData 응답 만들기 ─────────────────────────────────────────── */
  function buildAdminData(raw, month) {
    if (!raw || !raw.ok) return raw || { ok: false, message: '데이터를 불러오지 못했습니다.' };
    var today = raw.today;
    var mon = month || raw.month || today.substr(0, 7);
    var settings = {};
    for (var sk in (raw.settings || {})) settings[sk] = raw.settings[sk];
    if (raw.teachers) settings['강사목록'] = JSON.stringify(raw.teachers);
    var mapped = {
      members: (raw.members || []).map(kMember),
      memberships: (raw.memberships || []).map(kMembership),
      products: (raw.products || []).map(kProduct),
      prices: (raw.prices || []).map(kPrice),
      lockers: (raw.lockers || []).map(kLocker),
      lockerAssign: (raw.locker_assign || []).map(kLockerAssign),
      attendanceTop: (raw.attendance_top || []).map(kAttendance),
      lessonRows: (raw.lesson_rows || []).map(kAttendance),
      salesMonth: (raw.sales_month || []).map(kSale),
      salesAllTop: (raw.sales_all_top || []).map(kSale),
      cashMonth: (raw.cash_month || []).map(kCash),
      alertsTop: (raw.alerts_top || []).map(kAlert),
      extendTop: (raw.extend_top || []).map(kExtend)
    };
    var prodRows = mapped.products, priceRows = mapped.prices;
    var prodMap = {};
    for (var pi = 0; pi < prodRows.length; pi++) prodMap[cellStr(prodRows[pi]['상품ID'])] = prodRows[pi];
    var products = [];
    for (var pj = 0; pj < prodRows.length; pj++) products.push(productView(prodRows[pj], priceRows));
    var msRows = mapped.memberships;
    var memberships = [];
    var byMember = {};
    for (var mi = 0; mi < msRows.length; mi++) {
      var mv = membershipView(msRows[mi], today, prodMap);
      memberships.push(mv);
      if (!byMember[mv.memberId]) byMember[mv.memberId] = [];
      byMember[mv.memberId].push(mv);
    }
    for (var k in byMember) {
      if (!Object.prototype.hasOwnProperty.call(byMember, k)) continue;
      byMember[k].sort(function (a, b) {
        var d = membershipSortKey(a) - membershipSortKey(b);
        if (d !== 0) return d;
        return a.end < b.end ? 1 : (a.end > b.end ? -1 : 0);
      });
    }
    var memberRows = mapped.members;
    var pendingAll = [], pendingByMember = {};
    var rawPends = raw.pending_lockers || [];
    for (var pk = 0; pk < rawPends.length; pk++) {
      var rp = rawPends[pk];
      var pv = { id: cellStr(rp.id), memberId: cellStr(rp.member_id), saleId: num(rp.sale_id),
        floor: cellStr(rp.floor) || '상단', months: num(rp.months) || 1, amount: num(rp.amount),
        status: cellStr(rp.status) || '배정대기', assignedLockerNo: num(rp.assigned_locker_no),
        assignedAt: cellStr(rp.assigned_at), memo: cellStr(rp.memo), created: cellStr(rp.created_at),
        start: cellStr(rp.start_date), end: cellStr(rp.end_date) };
      pendingAll.push(pv);
      if (pv.status === '배정대기') {
        if (!pendingByMember[pv.memberId]) pendingByMember[pv.memberId] = [];
        pendingByMember[pv.memberId].push(pv);
      }
    }
    var members = [];
    for (var mj = 0; mj < memberRows.length; mj++) {
      var mid = cellStr(memberRows[mj]['회원ID']);
      members.push(memberView(memberRows[mj], byMember[mid] || [], memberLockerNos(mid, mapped.lockerAssign), pendingByMember[mid] || []));
    }
    var oa = { '미납': 0, '유효': 1, '만기예정': 2, '연기': 3, '수강권없음': 4, '환불': 5, '만료': 6 };
    members.sort(function (a, b) {
      var d = (oa[a.status] === undefined ? 9 : oa[a.status]) - (oa[b.status] === undefined ? 9 : oa[b.status]);
      if (d !== 0) return d;
      return a.name < b.name ? -1 : (a.name > b.name ? 1 : 0);
    });
    var lockers = lockerViews(today, settings, mapped);
    var att = attendanceAll(mapped.attendanceTop);
    var todayAtt = [];
    for (var ai = 0; ai < att.length; ai++) if (att[ai].date === today && isCheckinResult(att[ai].result)) todayAtt.push(att[ai]);
    var sales = salesView(mapped.salesMonth, mon);
    var salesAllFull = salesView(mapped.salesAllTop, '');
    var salesAll = salesAllFull;
    if (salesAll.length > 400) salesAll = salesAll.slice(0, 400);
    var cash = cashView(mapped.cashMonth, mon);
    var teachers = teacherList(settings);
    var dashboard = dashboardOf(members, memberships, today, mon, todayAtt);
    var vis = visitors(att, today);
    dashboard.todayVisitors = vis.length;
    dashboard.lockerTotal = lockers.length;
    dashboard.lockerUsed = 0; dashboard.lockerFree = 0;
    for (var lk = 0; lk < lockers.length; lk++) {
      if (lockers[lk].state === '빈락커') dashboard.lockerFree++;
      else dashboard.lockerUsed++;
    }
    var alertList = mapped.alertsTop.map(alertView);
    var alertUnread = raw.alert_unread;
    var alertTotal = raw.alert_total;
    dashboard.alertUnread = num(alertUnread);
    dashboard.alertTotal = num(alertTotal);
    return {
      ok: true, today: today, month: mon,
      academy: cellStr(settings['아카데미명']) || ACADEMY_DEFAULT,
      phone: cellStr(settings['연락처']) || ACADEMY_PHONE,
      teachers: teachers,
      teacherStats: teacherStats(teachers, memberRows, salesAllFull),
      groups: MEMBER_GROUPS,
      members: members, memberships: memberships, dashboard: dashboard, products: products,
      lockers: lockers, zones: lockerZones(lockers), pendingLockers: pendingAll,
      attendance: att.slice(0, 200), attendanceToday: todayAtt,
      attendanceRecent: recentAttendance(att, today, 7), visitors: vis,
      lessonStatus: lessonStatus(mon, settings, { memberRows: memberRows, lessonRows: mapped.lessonRows }, today),
      sales: sales, salesAll: salesAll, salesSummary: salesSummary(sales),
      cashbook: cash.rows, cashSummary: cash.summary,
      alerts: alertList.slice(0, 200), alertUnread: num(alertUnread), alertTotal: num(alertTotal),
      extendLog: extendLogViews(mapped.extendTop, 20),
      settings: settings, sheetUrl: DB_EDITOR_URL
    };
  }

  /* ══════════════════════════════════════════════════════════════════════
   *  관리자 화면용 서버 어댑터 — admin.html 의 callServer(fn, args) 를 받는다
   * ══════════════════════════════════════════════════════════════════════ */
  function needPin() {
    var pin = getPin();
    if (!pin) throw new Error('관리자 잠금을 먼저 풀어 주세요.');
    return pin;
  }
  function callAdmin(fn, args) {
    args = args || [];
    var pin;
    try { pin = needPin(); } catch (e) { return Promise.reject(e); }
    switch (fn) {
      case 'getAdminData':
        return rpc('gm_get_admin_data', { p_pin: pin, p_month: args[0] || '' })
          .then(function (raw) { return buildAdminData(raw, args[0] || ''); });
      case 'saveSettings': return rpc('gm_save_settings', { p_pin: pin, p_patch: args[0] || {} });
      case 'updateMember': return rpc('gm_update_member', { p_pin: pin, p_id: args[0], p_patch: args[1] || {} });
      case 'updatePaymentDetail': return rpc('gm_update_payment_detail', { p_pin: pin, p_row: String(args[0]), p_patch: args[1] || {} });
      case 'membershipHistory': return rpc('gm_membership_history', { p_pin: pin, p_id: args[0] });
      case 'cancelSale': return rpc('gm_cancel_sale', { p_pin: args[2], p_row: String(args[0]), p_reason: args[1] || '' });
      case 'numHistory': return rpc('gm_num_history', { p_pin: pin, p_id: args[0] });
      case 'saveLessonRows': return rpc('gm_save_lesson_rows', { p_pin: pin, p_id: args[0], p_rows: args[1] || [] });
      case 'adjustRemain': return rpc('gm_adjust_remain', { p_pin: pin, p_id: args[0], p_remain: String(args[1] === undefined ? '' : args[1]), p_reason: args[2] || '' });
      case 'dayAttendance': return rpc('gm_day_attendance', { p_pin: pin, p_member_id: args[0], p_date: args[1] || '' });
      case 'addAdminAttendance': return rpc('gm_add_admin_attendance', { p_pin: pin, p_member_id: args[0], p_membership_id: args[1], p_date: args[2] || '', p_time: args[3] === undefined || args[3] === null ? '' : String(args[3]) });
      case 'deleteAttendance': return rpc('gm_delete_attendance', { p_pin: args[1], p_row: String(args[0]) });
      case 'assignLocker': return rpc('gm_assign_locker', { p_pin: pin, p_locker_no: String(args[0]), p_member_id: args[1], p_months: String(args[2] === undefined || args[2] === null ? '1' : args[2]), p_memo: args[3] === undefined || args[3] === null ? null : String(args[3]), p_locker_pin: args[4] === undefined || args[4] === null ? null : String(args[4]), p_pay: args[5] || {}, p_pending_id: args[6] === undefined || args[6] === null || args[6] === '' ? null : String(args[6]), p_start_date: args[7] === undefined || args[7] === null || args[7] === '' ? null : String(args[7]), p_end_date: args[8] === undefined || args[8] === null || args[8] === '' ? null : String(args[8]) });
      case 'releaseLocker': return rpc('gm_release_locker', { p_pin: pin, p_no: String(args[0]) });
      case 'changeLocker': return rpc('gm_change_locker', { p_pin: pin, p_from: String(args[0]), p_to: String(args[1]), p_memo: args[2] === undefined || args[2] === null ? null : String(args[2]), p_locker_pin: args[3] === undefined || args[3] === null ? null : String(args[3]) });
      case 'checkoutVisitor': return rpc('gm_checkout_visitor', { p_pin: pin, p_at: args[0], p_member_id: args[1] });
      case 'markAlertsRead': {
        var ids = args[0];
        if (typeof ids === 'string') ids = ids ? [ids] : [];
        return rpc('gm_mark_alerts_read', { p_pin: pin, p_ids: ids || [] });
      }
      case 'saveProduct': return rpc('gm_save_product', { p_pin: pin, p_payload: args[0] || {} });
      case 'setProductActive': return rpc('gm_set_product_active', { p_pin: pin, p_id: args[0], p_active: !!args[1] });
      case 'savePriceRow': return rpc('gm_save_price_row', { p_pin: pin, p_payload: args[0] || {} });
      case 'deletePriceRow': return rpc('gm_delete_price_row', { p_pin: args[1], p_id: args[0] });
      case 'deleteProduct': return rpc('gm_delete_product', { p_pin: args[1], p_id: args[0] });
      case 'addCashEntry': return rpc('gm_add_cash_entry', { p_pin: pin, p_payload: args[0] || {} });
      case 'addTeacher': return rpc('gm_add_teacher', { p_pin: pin, p_name: args[0] || '' });
      case 'renameTeacher': return rpc('gm_rename_teacher', { p_pin: pin, p_old: args[0] || '', p_new: args[1] || '', p_sync: args[2] === undefined ? true : !!args[2] });
      case 'deleteTeacher': return rpc('gm_delete_teacher', { p_pin: pin, p_name: args[0] || '', p_replace: args[1] || '' });
      case 'setMemberTeacher': return rpc('gm_set_member_teacher', { p_pin: pin, p_id: args[0], p_teacher: args[1] || '' });
      case 'assignTeacher': return rpc('gm_assign_teacher', { p_pin: pin, p_teacher: args[0] || '', p_ids: args[1] || [] });
      case 'autoExtendPreview': return rpc('gm_auto_extend_preview', { p_payload: args[0] || {} });
      case 'batchExtend': return rpc('gm_batch_extend', { p_pin: pin, p_payload: args[0] || {} });
      case 'registerMember': return rpc('gm_register_member', { p_pin: pin, p_payload: args[0] || {} });
      case 'addMembership': return rpc('gm_add_membership', { p_pin: pin, p_member_id: args[0], p_payload: args[1] || {} });
      case 'extendMembership': return rpc('gm_extend_membership', { p_pin: pin, p_id: args[0], p_payload: args[1] || {} });
      case 'transferMembership': return rpc('gm_transfer_membership', { p_pin: pin, p_id: args[0], p_payload: args[1] || {} });
      case 'setHold': return rpc('gm_set_hold', { p_pin: pin, p_id: args[0], p_hold: !!args[1], p_payload: args[2] || {} });
      case 'extendDays': return rpc('gm_extend_days', { p_pin: pin, p_id: args[0], p_payload: args[1] || {} });
      case 'refundPreview': return rpc('gm_refund_preview', { p_pin: pin, p_id: args[0] });
      case 'refundMembership': return rpc('gm_refund_membership', { p_pin: pin, p_id: args[0], p_method: args[1] || '카드', p_custom: args[2] === undefined || args[2] === null ? null : String(args[2]) });
      case 'settleUnpaid': return rpc('gm_settle_unpaid', { p_pin: pin, p_id: args[0], p_method: args[1] || '카드' });
      case 'deleteMember': return rpc('gm_delete_member', { p_pin: args[1], p_id: args[0] });
      case 'doCheckin': return rpc('gm_kiosk_checkin', { p_member_id: args[0], p_membership_id: args[1] || null });
      case 'exportAll': return rpc('gm_export_all', { p_pin: pin });
      default: return Promise.reject(new Error('서버 함수를 찾지 못했습니다: ' + fn));
    }
  }

  /* 키오스크(checkin.html) 어댑터 — PIN 없이 공개 RPC 만 사용 */
  function callKiosk(fn, args) {
    args = args || [];
    switch (fn) {
      case 'checkinInfo': return rpc('gm_kiosk_info', {});
      case 'lookupCheckin': return rpc('gm_kiosk_lookup', { p_suffix: args[0] || '' });
      case 'doCheckin': return rpc('gm_kiosk_checkin', { p_member_id: args[0], p_membership_id: args[1] || null });
      default: return Promise.reject(new Error('서버 함수를 찾지 못했습니다: ' + fn));
    }
  }

  function checkPin(pin) {
    return rpc('gm_check_pin', { p_pin: String(pin || '') }).then(function (ok) { return !!ok; });
  }

  global.GM = {
    url: SUPABASE_URL,
    dbEditorUrl: DB_EDITOR_URL,
    rpc: rpc,
    checkPin: checkPin,
    getPin: getPin, setPin: setPin, clearPin: clearPin,
    Server: { call: callAdmin },
    Kiosk: { call: callKiosk },
    Sync: { subscribe: syncSubscribe, notify: syncNotify, connect: syncWake, status: syncStatus,
      topic: SYNC_TOPIC, event: SYNC_EVENT, debounceMs: SYNC_DEBOUNCE_MS },
    Views: {
      buildAdminData: buildAdminData,
      membershipView: membershipView, memberView: memberView, productView: productView,
      lockerViews: lockerViews, lockerZones: lockerZones, salesView: salesView,
      salesSummary: salesSummary, cashView: cashView, lessonStatus: lessonStatus,
      attendanceAll: attendanceAll, visitors: visitors, dashboardOf: dashboardOf, checkinMemberCount: checkinMemberCount
    }
  };
})(typeof window !== 'undefined' ? window : (typeof globalThis !== 'undefined' ? globalThis : this));
