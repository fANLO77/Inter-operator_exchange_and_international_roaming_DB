--SELECT - "Список сущностей"

-- 1. Реестр операторов связи с техническими идентификаторами
SELECT operator_id, operator_name, country_code, mcc_mnc, status 
FROM operators;

-- 2. Реестр абонентов с привязкой к тарифным планам
SELECT subscriber_id, imsi, msisdn, tariff_plan, roaming_eligible 
FROM subscribers;

-- 3. Каталог тарифных ставок по типам услуг
SELECT rate_id, agreement_id, service_type, rate_per_unit, unit_type, valid_from, valid_to 
FROM tariff_rates;

-- 4. Журнал роуминговых сессий (CDR-детализация)
SELECT session_id, subscriber_id, visited_operator_id, session_start, session_end, service_type, cdr_status 
FROM roaming_sessions;

-- 5. Реестр периодических актов взаиморасчётов
SELECT settlement_id, agreement_id, period_start, period_end, amount_due, currency, status 
FROM billing_settlements;

-- 6. Журнал оповещений системы фрод-мониторинга
SELECT alert_id, subscriber_id, visited_operator_id, alert_type, severity, threshold_value, actual_value, triggered_at 
FROM roaming_alerts;

--WHERE - "Выборка по заданным параметрам"

-- 7. Активные межоператорские соглашения с расчётами в USD
SELECT agreement_id, home_operator_id, roaming_operator_id, agreement_date, settlement_currency 
FROM roaming_agreements 
WHERE status = 'active' AND settlement_currency = 'USD';

-- 8. Абоненты с Premium-тарифами, имеющие доступ к роумингу
SELECT msisdn, tariff_plan, home_operator_id 
FROM subscribers 
WHERE tariff_plan LIKE '%Premium%' AND roaming_eligible = TRUE;

-- 9. Сессии передачи данных с аномально высоким потреблением (>100 МБ)
SELECT session_id, subscriber_id, visited_operator_id, data_volume_mb, service_type 
FROM roaming_sessions 
WHERE data_volume_mb > 100.0 AND service_type IN ('data_3g', 'data_4g', 'data_5g');

-- 10. Критические и высокие инциденты безопасности за 2024 год
SELECT alert_id, alert_type, actual_value, triggered_at, action_taken 
FROM roaming_alerts 
WHERE severity IN ('high', 'critical') 
  AND triggered_at BETWEEN '2024-01-01 00:00:00' AND '2024-12-31 23:59:59';

-- JOIN - "Сводные отчёты"

-- 11. Расширенный реестр: Абонент + Название домашнего оператора
SELECT s.msisdn, s.tariff_plan, o.operator_name AS home_operator_name, o.country_code
FROM subscribers s
JOIN operators o ON s.home_operator_id = o.operator_id;

-- 12. Детализация CDR: Сессия + Посещаемый оператор
SELECT rs.session_id, rs.service_type, rs.duration_sec, rs.direction, o.operator_name AS visited_operator_name
FROM roaming_sessions rs
JOIN operators o ON rs.visited_operator_id = o.operator_id;

-- 13. Финансовый свод: Акт взаиморасчётов + Условия соглашения
SELECT bs.settlement_id, bs.period_start, bs.period_end, bs.amount_due, bs.currency, 
       ra.settlement_currency AS agreement_currency, ra.status AS agreement_status
FROM billing_settlements bs
JOIN roaming_agreements ra ON bs.agreement_id = ra.agreement_id;

-- 14. Контекст оповещений: Оповещение + Абонент + Посещаемый оператор
SELECT a.alert_id, a.severity, a.action_taken, s.msisdn, o.operator_name AS visited_operator
FROM roaming_alerts a
JOIN subscribers s ON a.subscriber_id = s.subscriber_id
JOIN operators o ON a.visited_operator_id = o.operator_id;

--АГРЕГАЦИЯ (GROUP BY + COUNT/SUM/AVG) - "Статистика и аналитика"

-- 15. Статистика сессий по типам услуг (COUNT)
SELECT service_type, COUNT(*) AS session_count
FROM roaming_sessions
GROUP BY service_type;

-- 16. Суммарный объём трафика по посещаемым операторам (SUM)
SELECT visited_operator_id, SUM(data_volume_mb) AS total_data_mb
FROM roaming_sessions
GROUP BY visited_operator_id;

-- 17. Средняя длительность голосовых вызовов по домашним операторам (AVG)
SELECT s.home_operator_id, AVG(rs.duration_sec) AS avg_voice_duration_sec
FROM roaming_sessions rs
JOIN subscribers s ON rs.subscriber_id = s.subscriber_id
WHERE rs.service_type = 'voice'
GROUP BY s.home_operator_id;

-- 18. Общая сумма задолженностей по статусам актов (SUM)
SELECT status, SUM(amount_due) AS total_amount_due
FROM billing_settlements
GROUP BY status;

-- 19. Топ-5 операторов по количеству алертов (>3 шт) → [GROUP BY + COUNT + HAVING + ORDER BY + LIMIT]
SELECT visited_operator_id, COUNT(*) AS alert_count
FROM roaming_alerts
GROUP BY visited_operator_id
HAVING COUNT(*) > 3
ORDER BY alert_count DESC
LIMIT 5;

-- 20. Аналитика по временным периодам: Топ-3 месяца с наибольшей выручкой (>10 USD) → [CTE + SUM + HAVING + ORDER BY + LIMIT]
WITH monthly_settlements AS (
    SELECT 
        TO_CHAR(period_start, 'YYYY-MM') AS billing_month,
        SUM(amount_due) AS monthly_revenue
    FROM billing_settlements
    GROUP BY billing_month
)
SELECT billing_month, monthly_revenue
FROM monthly_settlements
WHERE monthly_revenue > 10.00
ORDER BY monthly_revenue DESC
LIMIT 3;