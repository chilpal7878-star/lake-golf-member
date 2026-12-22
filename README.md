# ⛳ 레이크프리미엄골프아카데미 회원관리 (Supabase · GitHub Pages)

기존 구글 시트 + Apps Script(`golf-gym-sample/` v10.19) 회원관리 앱을 **Supabase(서울 프로젝트 `ycwupnkpbkvjnzvpdnex`) + GitHub Pages**로 옮긴 버전입니다.
레이크프리미엄골프아카데미 회원관리 앱(회원·수강권·락커 228칸·출석 키오스크·통합결제·매출/통계·수입지출·상품/가격·강사)의 모든 기능을 그대로 유지합니다.

- 회원관리: `index.html` → `admin.html` (관리자 PIN 잠금)
- 출석 키오스크: `index.html?mode=checkin` → `checkin.html` (또는 `checkin.html` 직접)
- 공용 코어: `app-core.js` (Supabase RPC 호출 + 화면용 뷰 계산)
- DB 스키마: `supabase/schema.sql` · 배포 도우미: `supabase/deploy.py` · E2E 테스트: `supabase/test_e2e.py`
- 회원 데이터 초기화: `supabase/reset_members.sql`

## 1. 레슨 예약 앱(`lake-golf-lesson`)과 100% 분리

- 테이블·함수는 **전부 `gm_*`** 입니다. 레슨 앱의 `pros` / `bookings` / `cancellations` / `blocked_slots` / `holidays` 는 **읽지도, 쓰지도, 외래키로 잇지도, 트리거로 건드리지도 않습니다.**
- `admin.html` 의 `예약현황` 버튼은 레슨 앱(`https://chilpal7878-star.github.io/lake-golf-lesson/?mode=admin`)으로 가는 **평범한 링크** 하나뿐입니다.
- RLS 는 `gm_*` 테이블 전부 켜져 있고(정책 없음 = anon 직접 접근 불가), 화면은 `security definer` RPC 로만 동작합니다.
- 헬퍼 함수는 `public/anon/authenticated` 실행 권한을 회수했고, **공개 RPC 43개만** anon·authenticated 실행을 허용합니다 (`schema.sql` 끝의 권한 블록).

## 2. 테이블 (`gm_*`, 15개)

| 테이블 | 내용 |
|---|---|
| `gm_members` | 회원 (회원ID `M001`… · 회원번호 · 이름 · 연락처 · 담당강사 · 회원그룹 · 메모 …) |
| `gm_memberships` | 수강권 (수강권ID `S001`… · 시작/종료일 · 총/잔여 횟수 · 횟수제 · 금액/미납 · 상태 · 홀딩 · 연기이력 · 메모) |
| `gm_products` | 상품 4종 (레슨권 · 종일 이용권 · 주간 이용권 · 쿠폰) |
| `gm_prices` | 가격행 22개 (PR001~PR022 — 플렉스짐과 100% 동일) |
| `gm_lockers` | 락커 228칸 (상단 103 / 하단 125, 그룹·구역·위치 그대로) |
| `gm_locker_assign` | 락커 배정 (사용/반납 · 기간 · 비번 · 슬롯) |
| `gm_pending_lockers` | 락커 후지정 결제 (번호 미지정 결제 → 추후 빈 락커 번호를 추가결제 0원으로 배정 · 배정대기/배정완료/취소 · 매출 `sale_id` 연결) |
| `gm_attendance` | 출석 (일시 · 처리결과 · 잔여회수 · 락커 · 강사 · 예약시간 · 메모) |
| `gm_sales` | 매출 (구분: 신규/재등록/레슨/락커/연장/환불/수납/양도 · 수단 · 카드/현금금액 · 할인 · 미수 · 취소) |
| `gm_income_expense` | 수입지출 |
| `gm_settings` | 설정 (아카데미명 · 연락처 · 락커요금 · 환불위약금율 · 환불수수료율 · 일일기준가 · 재입실대기분 · 운영시간 · 정기휴무 · 관리자비밀번호 · 강사목록) |
| `gm_instructors` | 담당강사 4명 (최서인프로 · 이원프로 · 이운희프로 · 전설의인물) |
| `gm_alerts` | 만기·미납·조기방문 알림 |
| `gm_history` | 수강권 변경 이력 (등록/연장/수정/연기/양도/추가 …) |
| `gm_extend_log` | 일괄 기간연장 이력 |

## 3. 주요 RPC (`gm_*`)

- 조회: `gm_check_pin` · `gm_get_admin_data` · `gm_export_all`(CSV 백업) · `gm_num_history` · `gm_day_attendance` · `gm_membership_history` · `gm_refund_preview` · `gm_auto_extend_preview`
- 회원: `gm_register_member` · `gm_add_membership` · `gm_update_member` · `gm_delete_member`(PIN 확인, 매출·출석·이력 연쇄 삭제) · `gm_extend_membership` · `gm_extend_days` · `gm_set_hold` · `gm_transfer_membership` · `gm_refund_membership` · `gm_settle_unpaid`
- 결제: `gm_update_payment_detail` (**v10.20 결제 상세 수정** — 결제일·수단·카드/현금·할인·미수·강사·기간·횟수·메모 + **상품 변경**(`priceId` / `p_price_id`) + 결합상품 짝 동기화 + 이력) · `gm_cancel_sale`(PIN 확인)
  - `p_patch.priceId`(또는 `p_price_id`)를 주면 연결된 수강권의 **상품·가격행·상품명·분류·개월·횟수제 여부·총/잔여 횟수**를 새 상품 기준으로 바꾸고, `gm_sales.membership_name` 도 새 상품명으로 바꿉니다. 입장시간 제한은 수강권의 `product_id`(→`gm_products.attend_start/attend_end`)를 따라 **키오스크에 즉시 반영**됩니다(예: 주간 이용권 3개월 07:00~15:00 → 종일 이용권 3개월 07:00~23:00).
  - 개월 수가 바뀌면 `endDate`를 따로 주지 않았을 때 종료일을 시작일+개월×30−1로 자동 계산합니다. `환불·양도` 수강권과 `결합상품 분리 레슨권` 은 상품을 바꿀 수 없습니다. 상품 변경은 `gm_history` 에 구분 `상품변경`(상품·가격행·입장시간 상세)으로 남고, 수강권 메모에도 `[상품변경]` 줄이 붙습니다. 결합상품 본 수강권의 상품을 바꾸면 분리 레슨권의 `product_id`·메모의 상품명도 함께 맞춥니다.
- 락커: `gm_assign_locker` · `gm_change_locker` · `gm_release_locker`
  - **v10.23 락커 후지정**: 결제 항목에 `{type:'locker', deferred:true, lockerNo:0, months, floor:'상단'|'하단'}`(또는 `lockerNo:'DEFERRED'`)을 주면 번호 없이 락커 요금(선택 층 월요금×개월)으로 결제하고 `gm_pending_lockers` 에 `배정대기` 행을 만듭니다(`gm_sales` 에는 `구분: 락커`, `수강명: 락커 골프 상단/하단 N개월` — v10.30부터). `gm_assign_locker(..., p_pending_id)` 로 빈 락커를 배정하면 개월 수는 후지정 건을 따르고 **추가 매출 없이 0원**으로 배정되며, 후지정 행은 `배정완료`(배정 번호·일시)가 되고 원 매출 메모에 `→ N번 배정` 이 붙습니다. 배정대기 중 결제를 취소(`gm_cancel_sale`)하면 후지정도 `취소`, 회원 삭제 시 함께 지워집니다. 후지정 대기도 락커 3칸 제한에 포함됩니다.
  - 관리자 화면: `신규회원등록`·`회원통합결제` 의 락커 선택에 **`락커 후지정 (번호 미지정)`** + 기준 층 선택(상단/하단 요금). 회원카드·회원목록·락커현황에 `락커 후지정 대기 (N개월)` 와 `번호 배정 »` 버튼이 보이고, 빈 락커 배정 모달에서 후지정 회원을 고르면 **`후지정 결제 건 사용 (N개월 · 추가결제 0원)`** 이 자동 체크됩니다(끄면 새로 결제).
- 출석/레슨: `gm_add_admin_attendance` · `gm_delete_attendance`(PIN 확인, 잔여 복구) · `gm_save_lesson_rows` · `gm_adjust_remain` · `gm_checkout_visitor`
  - `gm_save_lesson_rows` 의 예약시간(`plan`)·방문시간(`visit`)은 **24시간 `HH:MM`**(00:00~23:59)으로 저장합니다. `1930`·`9:30` 같은 입력도 `19:30`·`09:30` 으로 정규화하고, `25:61`·`2460` 처럼 범위를 벗어난 시간은 거부합니다.
  - **v10.21**: 방문시간(`visit`)이 비어 있으면 예약시간(`plan`)을 복사하지 않고 `at` 을 날짜(`YYYY-MM-DD`)만으로 저장합니다 → 회차 창 `방문시간`은 `--:--`(빈칸)으로 표시됩니다. 회원이 실제로 출석(키오스크 `gm_kiosk_checkin` · 관리자 `gm_add_admin_attendance`, 오늘)하면 오늘의 `레슨예약` 행 중 방문시간이 비어 있는 행(`length(at) < 16`)에 실제 출석 시각을 자동으로 기록하고 처리결과를 `레슨`(출석완료)으로 바꿉니다(`gm_stamp_today_lessons`). 종일/주간 이용권만 출석해도 오늘 레슨이 함께 출석 처리되고, 키오스크 팝업 `오늘 레슨 예약` 도 `14:00 (최서인프로) · 출석완료` 로 표시됩니다.
- 상품/설정/강사/알림: `gm_save_product` · `gm_save_price_row` · `gm_set_product_active` · `gm_delete_price_row`(PIN 확인) · `gm_delete_product`(PIN 확인, 가격행 연쇄 삭제) · `gm_save_settings` · `gm_add_cash_entry` · `gm_add_teacher` · `gm_rename_teacher` · `gm_delete_teacher` · `gm_set_member_teacher` · `gm_assign_teacher` · `gm_mark_alerts_read` · `gm_batch_extend`
- 키오스크(공개): `gm_kiosk_info` · `gm_kiosk_lookup` · `gm_kiosk_checkin`
  - `gm_kiosk_checkin` 응답에 **v10.19 레슨 남은횟수 · 오늘 레슨 예약** (`lessonRemainText` · `lessonPasses` · `lessonBookings` · `lessonBookingText`)을 포함합니다. 회원관리 DB(`gm_memberships` / `gm_attendance`)만 읽습니다.

### v10.33 실시간 동기화 (Supabase Realtime Broadcast) · 유휴 트래픽 절감

- **무엇이 바뀌었나**: 다른 기기·탭이 저장하면 **즉시(1초 안)** 조용히 새로고침되고, 평소 확인 주기는 **관리자 8초 → 60초**, **키오스크 15초 → 60초**로 늘렸습니다. 유휴 상태 DB 요청이 약 **87%** 줄어듭니다.
- **방송 (`GM.Sync`, `app-core.js`)**: Supabase Realtime WebSocket(`wss://<project>.supabase.co/realtime/v1/websocket?apikey=<anon>&vsn=1.0.0`)을 공식 `supabase-js` 없이 직접 연결해 공개 채널 **`realtime:gm-sync`** 에 `phx_join` 합니다(`broadcast { ack:false, self:false }, presence { enabled:false }`).
  - **보낼 때**: `rpc()` 가 쓰기 RPC(조회 RPC 10개 `gm_get_admin_data`·`gm_kiosk_info`·`gm_kiosk_lookup`·`gm_check_pin`·`gm_membership_history`·`gm_num_history`·`gm_day_attendance`·`gm_export_all`·`gm_auto_extend_preview`·`gm_refund_preview` 제외)의 응답이 성공(`ok !== false`)하면 `{ type:'broadcast', event:'gm-changed', payload:{ ts, by, rpc } }` 를 방송합니다. 소켓이 아직 없거나 끊긴 순간에는 `POST /realtime/v1/api/broadcast` 로 대신 알립니다.
  - **받을 때**: `gm-changed` 를 받으면 **250ms 디바운스** 후 구독자에게 알립니다. 관리자 `admin.html` 은 `refreshSilently()`(조용한 새로고침 — 열린 모달·입력 중 칸·스크롤 보존), 키오스크 `checkin.html` 은 `refreshInfo()`(상단 `이용중·오늘 출석` 만)를 돌립니다. 방송에는 회원 정보를 싣지 않고 타임스탬프만 실립니다.
  - **자기 탭 제외**: `self:false` 라서 저장한 탭은 자기 방송으로 중복 새로고침하지 않습니다. 같은 브라우저의 다른 탭·다른 기기는 각자 소켓으로 받습니다.
  - **끊김·실패 대비**: `onclose`/`phx_error` 시 2→4→8…→최대 60초 지수 백오프로 조용히 재연결하고 25초 하트비트를 보냅니다. 다시 붙으면 한 번 조용히 새로고침해 놓친 변경을 따라잡습니다. WebSocket 이 아예 없거나 막힌 환경에서는 오류 없이 **60초 폴백 폴링**만 돌아갑니다. 숨긴 탭(`document.hidden`)에서는 연결·폴링을 쉬고, 창을 다시 보면(`visibilitychange`·`focus`·`online`) 바로 재연결·새로고침합니다.
  - **진단**: `GM.Sync.status()` → `{ started, joined, socket, retry, everJoined, subs, lastAt, lastKind, tabId, topic, event, debounceMs }`. `GM.Sync.subscribe(fn)` 은 구독 해제 함수를 돌려줍니다.
- `admin.html`·`checkin.html` 은 `app-core.js?v=2` 로 캐시를 갱신합니다.
- 스키마·DB 변경 없음(`realtime.messages` 정책도 건드리지 않음 — 공개 채널 방송은 anon 키만으로 동작). `gm_*` 데이터·RPC 는 그대로입니다.

### v10.32 락커 연장 — 연장 시작일·연장 후 종료일 수동 설정

- **연장 모달(`openLockerModal` 사용 중/만료 락커 분기)**: `연장 시작일`(`#lExtStart`) · `연장 후 종료일`(`#lExtEnd`) 날짜 입력칸을 추가했습니다.
  - `연장 시작일` 기본값은 **기존 만료일 + 1일**입니다(이미 만료된 락커여도 오늘로 점프하지 않고 만료일 다음 날부터 이어 붙임 — 예: 만료일 `2026-12-10` → 기본 `2026-12-11`).
  - `연장 후 종료일`은 `연장 시작일 + 개월×30 − 1일`로 자동 계산되고, `연장 시작일`·`연장 기간`을 바꾸면 다시 계산됩니다. 날짜를 직접 고쳐 수동 종료일로 지정할 수도 있으며(`extEndManual`), 다시 `연장 기간`을 바꾸면 자동 계산으로 돌아갑니다.
  - 안내문: `기존 만료일(2026-12-10) 다음날부터 이어 붙입니다. 날짜는 직접 수정할 수 있습니다.`
  - `연장 요금`은 기존처럼 `월 요금 × 선택 개월 수`입니다.
- **서버(`gm_assign_locker` · `gm_assign_locker_row`)**: 선택 인자 `p_end_date`를 추가했습니다(기존 호출은 그대로 동작).
  - 같은 회원·같은 락커 연장 시 락커 배정 행의 최초 `start_date`는 유지하고 `end_date`만 새 종료일로 바꿉니다.
  - 이번 연장 시작일 = `p_start_date`(지정값) 또는 **기존 `end_date` + 1일**(이미 만료돼도 오늘로 점프하지 않음).
  - 새 종료일 = `p_end_date`(지정값, `연장 시작일` 이상이어야 함) 또는 `연장 시작일 + months×30 − 1일`. `p_end_date`가 날짜 형식이 아니거나 시작일보다 빠르면 거부합니다.
  - `gm_sales.period` 에는 이번 연장 기간 **`연장 시작일 ~ 새 종료일`** 을 저장합니다(예: `2026.12.11~2027.01.09`). 빈 락커 신규 배정·락커 후지정 배정은 기존과 같습니다.
  - `p_start_date` 는 이제 후지정 배정뿐 아니라 일반 배정·연장에서도 `gm_assign_locker_row` 로 전달됩니다(v10.31까지는 후지정 경로에서만 쓰였음).
  - `app-core.js` `assignLocker` 가 9번째 인자(`args[8]`)를 `p_end_date` 로 넘깁니다.
- **회원카드 결제내역·결제 상세 기간 표시(`saleScope`)**: `락커` 결제 줄은 매출에 저장된 기간(`gm_sales.period` — 연장 결제면 연장 기간)을 우선 표시하고, 비어 있을 때만 락커 배정 기간을 폴백으로 씁니다.
- 삭제·교체된 옛 시그니처: `gm_assign_locker(text×6, jsonb, text, text)` → `(..., text, text, text)` (10인자), `gm_assign_locker_row(text×6)` → `(text×7)` (7인자). 권한 블록도 새 시그니처로 맞췄습니다.

### v10.31 락커 연장 요금 버그 수정 · 회원카드 `연장` 버튼

- **사용 중 락커 모달(`openLockerModal`) 버그 수정**: 락커현황판에서 사용 중 락커를 열 때 `state.form`을 초기화하지 않아 `연장 요금`에 `빈 락커를 선택하면 요금이 여기에 표시됩니다.`가 뜨고 저장이 깨지던 문제를 고쳤습니다. 이제 `state.form = { mode:'locker', lockerNo, pickLocker:false, memberId, isExtend:true, months:1, paymentMethod:'카드', pendingId:'' }`로 초기화합니다.
- **연장 요금 · 연장 후 종료일**: `연장 기간`을 바꾸면 `월 요금 × N개월 = 합계`와 `연장 후 종료일`(사용 중이면 기존 종료일 + N개월×30일, 만료면 오늘부터 N개월×30−1일 — `gm_assign_locker_row`와 같은 계산)이 바로 바뀝니다. `카드+현금` 분할·`미납`도 그대로 동작합니다.
- **회원카드 → 기본정보 → `락커` 행 `연장` 버튼**: `변경` 옆에 `연장`(`openLockerExtendPicker()`)을 추가했습니다 — 락커 1칸이면 바로 연장 모달, 2~3칸이면 연장할 락커를 고르는 모달이 뜹니다.
- **비밀번호 보존**: 연장 모달에는 비밀번호 칸이 없으므로 `submitLockerAssign`이 빈 문자열 대신 `null`을 보내 기존 락커 비밀번호를 덮어쓰지 않습니다(서버 `gm_assign_locker_row`는 `p_pin`이 null이면 기존 비밀번호 유지).
- 서버 `gm_assign_locker`/`gm_assign_locker_row`는 변경 없음 — 연장 시 기존 종료일 다음 날부터 `개월×30`일 이어 붙이고 `gm_sales`에 `락커 <그룹> <층> <N>개월`·기간·금액·결제수단을 기록합니다.

### v10.30 락커 후지정 수강종목표기 — 일반 락커와 같은 `락커 골프 상단/하단 N개월`

- **결제내역 `수강종목`에서 `후지정` 표기 제거**: 락커 후지정 결제도 일반 락커 결제와 같은 형식으로 **`락커 골프 <상단|하단> <N>개월`**(예: `락커 골프 하단 4개월`)로 저장·표시됩니다. `gm_pay_items_from` · `gm_write_pay_items`(신규등록·통합결제 모두)에서 `락커 후지정 (N개월)` 대신 이 이름을 쓰고, `gm_assign_locker`로 번호를 배정하면 매출 `수강명`도 실제 배정된 락커 기준(`락커 <그룹> <층> <N>개월`, 예: `락커 골프 하단 2개월`)으로 바뀝니다.
- **관리자 화면**: 통합결제 장바구니의 락커 후지정 칸도 이름을 `락커 골프 <층> <N>개월`로, 태그는 `락커`로 표시합니다(메모의 `번호 미지정`·기간·`락커 후지정 대기 N개월` 배지·선택 드롭다운 `락커 후지정 (번호 미지정)`은 그대로).
- **기존 행 정리**: `app-core.js`의 `normSaleName`이 예전에 저장된 `락커 후지정 (N개월)` 매출명을 메모의 층(`하단`/`상단`) 기준 `락커 골프 <층> N개월`로 보여 주고, DB에 남아 있던 해당 행도 이 이름으로 바꿉니다.

### v10.29 락커 `번호 배정 »` — 회원 고정 표시(해당 회원만)

- **`번호 배정 »` 모달의 `회원` 칸 고정**: 회원카드·회원목록·락커현황의 `번호 배정 »` 그리고 `락커 후지정 대기` 바에서 모달을 열면(`openLockerAssignFor(memberId)` → `openLockerModal(0, memberId)`) `회원` 칸이 다른 회원까지 나열하는 드롭다운이 아니라 **그 회원 한 명만 보여 주는 고정 표시 상자**(`#lMemberView` — `전설 (6677 · 유효)` 형식, `#lMember` 는 같은 값의 hidden input)로 바뀝니다. 안내문은 `이 회원의 락커 번호만 배정합니다.`
- **락커 현황판에서 빈 락커를 직접 누를 때**는 회원이 미리 정해지지 않았으므로 기존처럼 전체 회원 드롭다운(`#lMember`)을 그대로 씁니다.

### v10.28 락커 후지정 — 번호 선택 드롭다운 + 결제일 기준 기간 설정

- **`번호 배정 »` 모달 — 빈 락커 선택 드롭다운**: 회원카드·회원목록·락커현황의 `번호 배정 »` 버튼을 누르면 첫 번째 빈 락커를 자동으로 고르지 않고, 모달 제목이 `락커 번호 선택`(선택 전)으로 시작하며 **`빈 락커` 드롭다운(`#lLockerNo`, `-- 빈 락커 선택 --` + 빈 락커 `N번 (그룹 구역 · 층 · 월 rate원)`)** 이 나옵니다. 번호를 고르면 제목·부제(그룹 구역 · 층 · 월요금)와 `락커 요금` 이 바뀌고, 고르지 않고 `배정하기` 를 누르면 **`배정할 빈 락커 번호를 선택해 주세요.`** 로 막습니다. 기본정보 → `락커` 칸은 실제 락커가 없으면 계속 `-` + `락커 후지정 대기 N개월` 배지 + `번호 배정 »` 입니다.
- **후지정 기간(시작일=결제일)**: `gm_pending_lockers` 에 `start_date` · `end_date` 컬럼 추가(`alter table ... add column if not exists`), `gm_sales` 에 표시용 `period` 컬럼 추가.
  - `신규회원등록`·`회원통합결제` 의 `락커 후지정` 선택 시 **`락커 후지정 시작일`** 칸이 나옵니다(비워 두면 결제일이 시작일). 종료일 = 시작일 + 개월×30−1일. 미리보기·장바구니에 `시작 ~ 종료` 를 표시합니다.
  - 서버(`gm_pay_items_from` · `gm_write_pay_items`)는 시작일을 `항목 startDate → lockerStartDate → payDate → startDate → 오늘` 순으로 정하고, 종료일과 함께 `gm_pending_lockers.start_date/end_date` 와 `gm_sales.period`(`YYYY.MM.DD~YYYY.MM.DD`)에 저장합니다. `결제내역` 의 `기간 / 횟수` 는 이제 후지정 락커 줄에도 `2026.12.21 ~ 2027.04.19` 로 표시됩니다(배정 후에는 락커 배정 기간 표시).
  - `gm_assign_locker(..., p_pending_id, p_start_date)` 는 후지정 행에 저장된 기간을 그대로 승계해 `gm_locker_assign` 을 만들고(시작일을 `p_start_date` 로 주면 그 시작일로 다시 계산), 완료된 후지정 행의 기간도 맞춥니다.
  - `결제 상세 → 수정`(`gm_update_payment_detail`)에서 락커(후지정·배정 락커) 결제의 `락커 시작일` · `락커 종료일` 을 바꿀 수 있고, `gm_sales.period` · `gm_pending_lockers.start_date/end_date` · 배정된 `gm_locker_assign` 기간이 함께 바뀝니다. (락커 결제에 횟수 수정은 거부)
- `supabase/test_e2e.py`: 섹션 `6c. v10.28 락커 후지정 기간 설정` 추가(결제일=시작일 · 상세 수정 · 배정 시 기간 승계 · p_start_date 이어쓰기 · 배정 후 수정) 및 락커 결제 기간 수정 테스트 갱신 — **PASS 285 | FAIL 0**.

### v10.27 만료 수강권·락커 빨간 취소선 + 만료 수강권 횟수권 내역 `종료된 수강권 예약 불가`

- **만료 상품 이름 빨간 취소선**: 기간이 끝난 이용권, 레슨권(횟수가 남아 있어도), 락커는 회원카드 `수강기간`·`락커` 칩, `결제내역`(수강종목), `수강내역`(수강명), `락커내역`(락커명)에서 이름이 빨간색(`#dc2626`/`#b91c1c`) + 취소선으로 표시됩니다. 만료회원 목록(`만기` 필터)의 수강명도 같습니다. `saleExpired`·`msExpired`가 `status === '만료'` 또는 `end < 오늘`을 기준으로 판단합니다(환불·취소 건 제외).
- **`횟수권 내역`(`[개인예약]`) — 만료·환불 수강권 잠금**: 만료(`status === '만료'` 또는 `end < 오늘`)·환불된 수강권의 회차 창을 열면 이미 기록된 회차(1..k)는 그대로 보이고 편집·삭제할 수 있지만, 남은 빈 회차(k+1..총회차)는 입력칸 없이 가운데 열(예약시간·방문시간·메모)을 합친 빨간 굵은 안내 **`종료된 수강권 예약 불가`** 로 표시됩니다(플렉스짐 프로 화면과 동일).
- **서버 차단(`gm_save_lesson_rows`)**: 기간이 끝난 수강권(`end_date < 오늘`)에 새 레슨 회차(예약)를 추가하려 하면 `종료된 수강권은 예약할 수 없습니다.`로 거부합니다. 기존 회차 수정·삭제는 계속 허용합니다.

### v10.26 신규회원등록 `회원번호` 입력칸 · 중복 방지

- **`신규회원등록` 모달에 `회원번호` 칸 추가**: `이름` 옆에 `회원번호`(`#fMemberNo`)가 생겼습니다. `연락처`를 입력하면 숫자만 뽑아 **뒤 4자리**가 자동으로 채워지고, 그 번호를 다른 회원이 쓰고 있으면 칸이 빨갛게 변하며 바로 아래에 `⚠ 이미 사용 중인 회원번호입니다 (이름 · 상태)` 안내가 뜹니다. 겹치지 않으면 `✓ 사용 가능한 회원번호`(초록)가 표시됩니다. 회원번호를 직접 고치면 그 값이 우선하며(자동 채우기 중단), 칸을 비우면 다시 연락처 뒤 4자리 자동 채우기로 돌아갑니다. `등록하기`는 `memberNo`를 `gm_register_member`에 함께 보냅니다.
- **`gm_register_member` 중복 회원번호 거부**: `memberNo`를 보내면 공백을 정리한 값이 이미 다른 회원의 회원번호일 때 `이미 사용 중인 회원번호(번호)입니다. 기존 회원의 회원번호를 변경하거나 다른 번호를 입력해 주세요.`로 거부합니다. `memberNo`가 비어 있으면 기존처럼 `gm_unique_member_no(연락처)`가 자동 생성합니다.
- **`gm_update_member` 회원번호 수정 검사**: `회원정보수정`에서 회원번호를 바꿀 때 다른 회원이 쓰는 번호면 거부합니다. 만료회원의 회원번호를 휴대폰 전체번호(예: `010-1234-5678`)로 바꿔 4자리 번호를 비워 두면, 신규 회원을 그 4자리로 등록할 수 있습니다.

### v10.25 오늘 출석 1명 기준 집계(달력은 그대로)

- **오늘 출석 = 출석한 고유 회원 수(1일 1명 = 1)**: 같은 회원이 하루에 이용권(이용권 출석)과 레슨(레슨 출석)을 함께 출석해 출석 기록이 2줄이어도 `오늘 출석`은 **1**로 잡힙니다. 회원 상세 달력의 출석 배지(`2`)·`방문현황`의 출석 기록 줄(2줄)·`이 달 출석` 건수는 지금처럼 기록 줄 수 그대로 유지됩니다.
  - `app-core.js`: `dashboard.todayCheckins`를 `todayAtt.length` 대신 `checkinMemberCount(todayAtt)`(고유 `memberId` 수, 회원ID가 빈 줄은 각각 1)로 계산.
  - `admin.html`: `통계/매출 → 출석통계`의 `오늘 출석`도 같은 기준(오늘·정상/재입실/관리자출석/레슨 결과의 고유 회원 수)으로 맞췄습니다.
  - `supabase/schema.sql`: `gm_kiosk_info()`의 `checkins`를 `count(*)` → `count(distinct coalesce(nullif(member_id,''), 'row:' || id::text))`로 변경해 키오스크 상단 `오늘 출석 N건`도 같은 값으로 표시됩니다.

### v10.24 표 칸 너비 고정 · 상품·가격행 삭제(PIN 1004) · 상품관리 정리

- **표 칸 너비 고정**: 회원카드 `기본정보`(`.fgt`)와 하단 내역 표(`#histTable`, 6개 탭)를 `table-layout:fixed` + `<colgroup>` 으로 바꿔 **내용이 있든 없든 열 경계가 항상 같습니다**. `.fgt` 는 `th` 112px(모바일 92px) · 값 칸 두 개가 나머지 폭의 정확히 50%씩(대칭)이고 일반 행 높이는 36px 로 일정합니다. 내역 표는 탭별로 열 폭을 고정했습니다(전체결제내역: 번호 46 · 결제일 104 · 수강종목 23% · 상태 92 · 기간/횟수 auto · 결제금액 112 · 강사 96 · 설정 164px). 1180px 이하에서는 표 최소폭(전체 900 · 수강 720 · 레슨 420 · 락커 420px)으로 `.tablewrap` 안에서 가로 스크롤합니다.
- **상품관리 `삭제` (관리자 비밀번호 1004)**: `gm_delete_price_row(p_pin, p_id)` · `gm_delete_product(p_pin, p_id)` RPC 추가 — PIN 확인 후 가격행 1개, 또는 상품과 그 가격행 전체를 삭제합니다(`gm_*` 테이블에 외래키가 없고 수강권·매출은 자기 행에 이름·금액·기간을 보관하므로 기존 기록은 그대로 남고 `usedMemberships` 건수를 함께 돌려줍니다). `상품관리` 탭의 가격행마다 `수정` 옆 `삭제`, 상품 헤더마다 `삭제` 버튼이 있고, 누르면 관리자 비밀번호(4자리) 입력 모달이 뜹니다. `app-core.js` `callAdmin` 에 `deletePriceRow` · `deleteProduct` 추가.
- **상품관리 화면 정리**: 상품 헤더에서 `LPGA > GDR · ` 분류 접두어를 빼고 상품명(`레슨권`·`종일 이용권` 등)만 붉은 굵은 제목(`#b42318`, 15.5px)으로 표시합니다. 표의 `분류`(GDR) 열 제거(7열). `상품 추가/수정` 모달에서 `상위 분류`·`하위 분류` 입력과 안내문을 빼고, 저장할 때 기존 값(또는 기본 `LPGA`·`GDR`)을 그대로 보내 DB·RPC 호환을 유지합니다.

### v10.23 락커 후지정 결제 · 달력 공휴일 · 기본정보 표 정리

- **락커 후지정 결제 → 추후 0원 번호 배정**: 위 `gm_pending_lockers` · `gm_assign_locker(p_pending_id)` · UI 흐름 참고.
- **회원 상세 달력 공휴일 표시**: `admin.html` 안에 자체 정적 `KR_HOLIDAYS`(2026-12~2028, 음력·대체공휴일) + `KR_FIXED_ANNUAL_HOLIDAYS`(매년 양력 8개)를 두고, 공휴일은 일요일과 같은 빨간색 숫자 + 붉은 배경 + 작은 라벨(예: `성탄절`·`설연휴`·`설 대체`)로 표시합니다. `title` 에도 날짜와 공휴일 이름이 붙고, 달력 범례에 `공휴일` 이 추가됩니다. 레슨 예약 앱 `holidays` 테이블과는 100% 분리(조회하지 않음).
- **회원카드 `기본정보` 표**: `th` 를 112px `white-space:nowrap` 으로 고정해 `회원가입일`·`유효 수강권` 이 두 줄로 깨지지 않게 하고, 표를 `width:100%`·`table-layout:auto` 로 바꿔 `.mform` 폭에 꽉 채워 오른쪽 큰 빈칸을 없앴습니다. `주소`·`메모` 행은 `colspan="3"` 으로 표 끝까지 이어집니다. 달력(`.ccard`)은 데스크톱에서 `clamp(400px,25vw,440px)`(1280~1600 400px · 1920 440px)로 넓혔고, 모바일(≤900px)에서는 `th` 92px + `table-layout:fixed`(td padding 6px, 담당강사 select 100%)로 카드 밖으로 넘치지 않게 했습니다.

### v10.22 자동 새로고침 (v10.33 에서 주기 변경 — 아래 v10.33 참고)

- **v10.33 부터 주기**: 관리자 **60초**(이전 8초), 키오스크 **60초**(이전 15초). 평소에는 이 주기로만 확인하고, 다른 기기·탭의 저장은 `gm-changed` 방송으로 즉시 반영합니다.
- **관리자 화면(`admin.html`)**: 화면이 보이고(`document.visibilityState === 'visible'`) PIN 잠금이 풀린 상태에서 **60초마다**(v10.22~10.32 는 8초) `gm_get_admin_data`를 조용히 다시 받아 바뀐 내용만 다시 그립니다. 창이 다시 활성화(`focus`)되거나 탭으로 돌아오면(`visibilitychange`) 바로 한 번 조용히 새로고침합니다.
  - 로딩 표시(`불러오는 중…`)·토스트를 띄우지 않고, 동시 요청은 `inFlight` 로 막으며 화면이 숨겨져 있으면 건너뜁니다. 받은 데이터가 이전과 같으면 다시 그리지 않습니다.
  - **입력 방해 없음**: 열린 모달은 닫거나 내용을 덮어쓰지 않습니다. 입력 중인 검색칸·전달사항 메모·설정 칸·회원카드 담당강사 드롭다운·담당강사 탭 입력/체크박스는 보존합니다(담당강사 이름 수정 중에는 강사 목록을 다시 그리지 않음). 스크롤 위치도 유지합니다.
  - **`[개인예약]` 횟수권 내역 창**: 열려 있고 아직 입력하지 않았으면 `gm_num_history` 를 다시 받아 `방문시간`·출석 상태를 자동 갱신합니다. 한 글자라도 입력하기 시작하면 그 창은 건드리지 않습니다.
  - 키오스크 출석·다른 관리자 PC의 회원/매출/레슨 수정이 `방문중`·`오늘 출석`·회원 목록·`[개인예약]` 방문시간·레슨현황에 자동 반영됩니다.
- **출석 키오스크(`checkin.html`)**: **60초마다**(v10.22~10.32 는 15초), 그리고 화면으로 돌아오거나 창이 활성화되면 `gm_kiosk_info` 만 조용히 다시 받아 아카데미명·`이용중 N명 · 오늘 출석 M건`만 갱신합니다. 입력 중인 번호 4자리·회원/수강권 선택 화면·결과 팝업은 건드리지 않습니다.

### v10.20 기능 반영

- **`[개인예약]`(`횟수권 내역`) 예약시간·방문시간 24시간제**: `<input type="time">`(브라우저가 `오후 02:00` 처럼 오전/오후를 강제로 표시)을 없애고, 24시간 `HH:MM` 텍스트 입력(`inputmode=numeric`, placeholder `--:--`, 빈칸은 연한 회색으로 실제 값과 구분)으로 바꿨습니다. `1400`→`14:00`, `930`→`09:30`, `9`→`09:00` 으로 blur/저장 시 자동 변환하고 `00:00`~`23:59` 밖의 값은 `bad` 표시와 함께 저장을 막습니다. `출석 상세 → 관리자 출석 추가`의 입실 시각도 같은 형식으로 바꿨습니다.
- **`결제 상세 → 수정` 에 `상품 변경`**: 활성 상품(가격행 22개)을 상품별 optgroup(상품명·입장시간·횟수/기간·가격·개월)으로 고르는 select. 상품을 바꾸면 `결제금액`·카드/현금/미수 분할·(개월 수가 바뀌면) `수강 종료일`·(횟수제 상품이면) `총/잔여 횟수`를 새 상품 기준으로 자동 채우고, `기존 결제금액 → 새 상품가 · 차액` 과 `입장시간 07:00~15:00 → 07:00~23:00 (키오스크 출석제한 즉시 반영)` 안내를 보여 줍니다. 저장 전에 금액·기간·횟수는 자유롭게 고칠 수 있습니다.
  - 예: 주간(오전) 이용권 3개월(390,000원) → 종일 이용권 3개월(450,000원) 선택 시 결제금액 450,000원·차액 +60,000원이 채워지고, 저장하면 수강권·매출내역·키오스크 입장시간·수강권 이력(`상품변경`)이 한 번에 바뀝니다.
  - `환불·양도` 수강권과 결합상품 분리 레슨권은 상품 변경이 잠깁니다(안내 문구 표시).

### v10.19 기능 반영

- `결제 상세` → `수정` 버튼 + 수정 모달 → `gm_update_payment_detail` (연결 수강권·결합상품 분리 행 기간/횟수 동기화, 수정 이력 기록) · `통계/매출` → `상세내역`
- 키오스크 `출석 완료` 팝업: **레슨 남은횟수** + **오늘 레슨 예약시간**
- 관리자 출석 삭제 시 `방문중`·`오늘 출석` 카운터 정확히 감소 (`isCheckinResult_` = 정상/재입실/관리자출석/레슨)
- `📥 엑셀 백업` 버튼: 전체 데이터를 CSV 파일 하나로 내려받기 (`gm_export_all`)

## 4. 관리자 PIN 잠금

GitHub Pages는 공개 주소이므로 관리자 화면(`admin.html`)은 **열 때 PIN을 확인**합니다.

- PIN 기본값은 `1004` (`gm_settings` 의 `관리자비밀번호` 행). 바꾸려면 DB에서
  `update public.gm_settings set value = '새PIN' where key = '관리자비밀번호';`
- PIN 확인은 DB(`gm_check_pin`)에서 하고, 통과한 PIN은 그 탭의 `sessionStorage`에만 보관됩니다(탭을 닫으면 다시 잠김). `🔒` 버튼으로 바로 잠글 수 있습니다.
- PIN 값 자체는 앱 코드·공개 화면에 들어 있지 않습니다.
- 결제 취소 · 출석 삭제 · 회원 삭제는 모달에서 관리자 비밀번호(4자리)를 한 번 더 확인합니다.

## 5. 배포 / 스키마 적용

```bash
# SUPABASE_ACCESS_TOKEN (Management API personal access token) 환경변수 필요
python3 supabase/deploy.py list
python3 supabase/deploy.py sql ycwupnkpbkvjnzvpdnex supabase/schema.sql   # 테이블·시드·함수·권한 (idempotent)
python3 supabase/deploy.py config ycwupnkpbkvjnzvpdnex                    # app-core.js 에 URL·anon key 기록
```

- `schema.sql` 은 **기준 시드**만 넣습니다: 설정 12개 · 담당강사 4명 · 상품 4종 · 가격행 22개 · 락커 228칸. 회원 데이터는 넣지 않습니다.
- GitHub Pages: 저장소 `chilpal7878-star/lake-golf-member` `main` 브랜치 루트.
  - 회원관리: https://chilpal7878-star.github.io/lake-golf-member/
  - 키오스크: https://chilpal7878-star.github.io/lake-golf-member/?mode=checkin

## 6. 테스트

```bash
python3 supabase/test_e2e.py        # RPC E2E (약 180개 검증). SUPABASE_ACCESS_TOKEN 이 있으면 테스트가 만든 행을 끝에 정리
```

- 회원 등록(결합상품 분리) → 통합결제(카드+현금/할인+미납) → 결제 상세 수정 → 락커(배정·변경·반납, 3칸 제한) → 상품 연장·일수 연장 → 홀딩 → 양도(신규 양수인·수수료) → 레슨 회차 원장·출석·횟수 정리 → 결제 취소(PIN) → 상품/가격/수입지출/설정/강사 → 일괄 기간연장 → 키오스크(lookup/checkin/레슨 남은횟수 문구) → 환불·회원 삭제 → 이력·알림 까지 확인합니다.

## 7. 회원 데이터 초기화

```sql
-- supabase/reset_members.sql
truncate table gm_history, gm_attendance, gm_sales, gm_locker_assign, gm_memberships,
  gm_members, gm_income_expense, gm_alerts, gm_extend_log restart identity;
```

- 지워지는 것: 회원 · 수강권 · 출석 · 매출 · 수강권이력 · 락커 배정 · 수입지출 · 알림 · 기간연장이력
- 유지되는 것: 상품 4종 · 가격행 22개 · 락커 228칸(상단 103 / 하단 125 번호·위치 그대로) · 담당강사 4명 · 설정
- 실행 후: 회원 0명, 락커 228칸 모두 빈락커.

## 8. 이전 구글 시트 데이터

이전 시트에 있던 회원 1명(이창훈, `6671`)의 스냅샷은 `supabase/legacy_sheet_snapshot_2026-12-21.json` 에 보관만 하고, 2026-12-22 요청으로 DB 회원 데이터는 초기화(0명) 상태입니다.
