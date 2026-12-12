WITH hoje AS (SELECT CAST(current_timestamp AT TIME ZONE 'America/Sao_Paulo' AS date) AS d),
s AS (SELECT user_id, created_at FROM data_platform_gold_prod.dim_learnworlds_student WHERE NOT is_staff),
e AS (SELECT user_id, event_date, activity, course_id FROM data_platform_silver_prod.learnworlds_events WHERE NOT is_impersonation),
clin AS (SELECT user_id, min(event_date) clinic_start FROM e
  WHERE regexp_like(lower(coalesce(course_id,'')), 'clinic|carpa|trilha fundamental|pilares')
    AND activity IN ('enrollment','manual_enrollment','on_user_group_bulk_import_and_enroll','visit_course','free_enrollment','purchase')
  GROUP BY 1),
susp AS (SELECT user_id, min(event_date) suspend_date FROM e WHERE activity = 'user_suspend' GROUP BY 1),
act AS (SELECT user_id,
   array_join(array_agg(CAST(date_diff('day', DATE '2024-01-01', access_date) AS varchar) ORDER BY access_date), ',') act_days,
   array_join(array_agg(CAST(logins AS varchar) ORDER BY access_date), ',') act_logins,
   array_join(array_agg(CAST(student_events AS varchar) ORDER BY access_date), ',') act_events
  FROM data_platform_gold_prod.fct_learnworlds_access_daily WHERE is_active_day GROUP BY 1),
cc AS (SELECT user_id, array_join(array_agg(CAST(date_diff('day', DATE '2024-01-01', event_date) AS varchar) ORDER BY event_date), ',') complete_days
  FROM e WHERE activity = 'complete_course' GROUP BY 1),
lv AS (SELECT user_id, array_join(array_agg(DISTINCT CAST(date_diff('day', DATE '2024-01-01', event_date) AS varchar)), ',') live_days
  FROM e WHERE activity IN ('live_session_attended','live_session_manually_attended') GROUP BY 1),
vc AS (SELECT user_id, array_join(array_agg(CAST(d AS varchar) || ':' || CAST(n AS varchar) ORDER BY d), ',') visit_days FROM (
   SELECT user_id, date_diff('day', DATE '2024-01-01', event_date) d, count(DISTINCT course_id) n
   FROM e WHERE activity = 'visit_course' GROUP BY 1, 2) GROUP BY 1),
ate AS (SELECT date_diff('day', DATE '2024-01-01', max(access_date)) dados_ate FROM data_platform_gold_prod.fct_learnworlds_access_daily)
SELECT s.user_id, CAST(date_diff('day', DATE '2024-01-01', CAST(s.created_at AS date)) AS integer) reg_day,
  date_diff('day', DATE '2024-01-01', clin.clinic_start) clinic_day, date_diff('day', DATE '2024-01-01', susp.suspend_date) suspend_day,
  act.act_days, act.act_logins, act.act_events, cc.complete_days, lv.live_days, vc.visit_days, ate.dados_ate
FROM s JOIN clin ON clin.user_id = s.user_id CROSS JOIN hoje CROSS JOIN ate
LEFT JOIN susp ON susp.user_id = s.user_id LEFT JOIN act ON act.user_id = s.user_id
LEFT JOIN cc ON cc.user_id = s.user_id LEFT JOIN lv ON lv.user_id = s.user_id LEFT JOIN vc ON vc.user_id = s.user_id
WHERE clin.clinic_start >= date_add('day', -331, hoje.d)
ORDER BY s.user_id
