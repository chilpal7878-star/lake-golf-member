-- ── 회원 데이터 초기화 (2026-12-22 이창훈님 요청) ─────────────────────────────
--   지우는 것: 회원 · 수강권 · 출석 · 매출 · 수강권이력 · 락커 배정 · 수입지출 · 알림 · 기간연장이력
--   그대로 두는 것: 상품 4종(gm_products) · 가격행 22개(gm_prices) ·
--                 락커 228칸(gm_lockers: 상단 103 / 하단 125 위치·번호 그대로) ·
--                 담당강사 4명(gm_instructors) · 설정(gm_settings)
--   * gm_lockers 자체는 손대지 않으므로 락커 번호와 상/하단 배치가 그대로 유지됩니다.
--     락커 배정(gm_locker_assign)만 비워져 228칸 모두 '빈락커'가 됩니다.
truncate table
  public.gm_history,
  public.gm_attendance,
  public.gm_sales,
  public.gm_locker_assign,
  public.gm_pending_lockers,
  public.gm_memberships,
  public.gm_members,
  public.gm_income_expense,
  public.gm_alerts,
  public.gm_extend_log
restart identity;
