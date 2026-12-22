-- =====================================================================
-- 05_cuotas.sql
-- Resume el comportamiento de pago de cuotas en créditos anteriores de
-- Home Credit a una fila por cliente.
-- Resultado: home_credit_analytics.var_cuotas
-- Días negativos respecto a la solicitud actual: pago tarde si
-- DAYS_ENTRY_PAYMENT > DAYS_INSTALMENT.
-- =====================================================================

CREATE OR REPLACE TABLE `macro-peru.home_credit_analytics.var_cuotas` AS
WITH por_cuota AS (
  -- Paso 1: una fila por cuota (junta los pagos parciales)
  SELECT SK_ID_CURR, SK_ID_PREV, NUM_INSTALMENT_VERSION, NUM_INSTALMENT_NUMBER,
         MAX(DAYS_INSTALMENT) AS dia_vencimiento,
         MAX(DAYS_ENTRY_PAYMENT) AS dia_pago,
         MAX(AMT_INSTALMENT) AS monto_cuota,
         SUM(AMT_PAYMENT) AS monto_pagado
  FROM `macro-peru.home_credit_raw.installments_payments`
  GROUP BY SK_ID_CURR, SK_ID_PREV, NUM_INSTALMENT_VERSION, NUM_INSTALMENT_NUMBER
)
-- Paso 2: una fila por cliente
SELECT
  SK_ID_CURR,
  COUNT(*) AS cuotas_n,
  AVG(IF(dia_pago > dia_vencimiento, 1, 0)) AS cuotas_pct_tarde,
  AVG(GREATEST(dia_pago - dia_vencimiento, 0)) AS cuotas_dias_atraso_prom,
  MAX(GREATEST(dia_pago - dia_vencimiento, 0)) AS cuotas_max_dias_atraso,
  COUNTIF(dia_pago - dia_vencimiento > 30) AS cuotas_n_atraso_30,
  -- Pagó menos de lo que debía (tolerancia de 1 unidad por redondeo)
  AVG(IF(monto_pagado < monto_cuota - 1, 1, 0)) AS cuotas_pct_pago_incompleto
FROM por_cuota
GROUP BY SK_ID_CURR;

-- ---------------------------------------------------------------------
-- Control: impago según el % de cuotas anteriores pagadas tarde
-- Resultado: sube de forma monótona. Sin cuotas previas 15 868 (5,98 %);
-- nunca tarde 136 644 (6,8 %); menos de 10 % 73 835 (7,8 %);
-- 10 % a 24 % 48 295 (9,9 %); 25 % o más 32 869 (12,3 %).
-- ---------------------------------------------------------------------

SELECT CASE
         WHEN v.SK_ID_CURR IS NULL THEN '0. Sin cuotas previas'
         WHEN v.cuotas_pct_tarde = 0 THEN '1. Nunca pagó tarde'
         WHEN v.cuotas_pct_tarde < 0.10 THEN '2. Menos de 10 % tarde'
         WHEN v.cuotas_pct_tarde < 0.25 THEN '3. 10 % a 24 % tarde'
         ELSE '4. 25 % o más tarde'
       END AS pagos_tarde,
       COUNT(*) AS clientes,
       ROUND(AVG(a.TARGET) * 100, 2) AS tasa_impago_pct
FROM `macro-peru.home_credit_analytics.app_limpia` AS a
LEFT JOIN `macro-peru.home_credit_analytics.var_cuotas` AS v ON a.SK_ID_CURR = v.SK_ID_CURR
GROUP BY pagos_tarde
ORDER BY pagos_tarde;
