-- =====================================================================
-- 03_bureau.sql
-- Resume el historial del buró (otras entidades) a una fila por cliente.
-- Resultado: home_credit_analytics.var_bureau
-- STATUS en bureau_balance: 0 = al día, 1 = 1-30 días de atraso,
-- 2 = 31-60, 3 = 61-90, 4 = 91-120, 5 = más de 120 o castigado,
-- C = cerrado, X = sin dato.
-- =====================================================================

CREATE OR REPLACE TABLE `macro-peru.home_credit_analytics.var_bureau` AS
WITH balance_por_credito AS (
  -- Paso 1: de meses a créditos
  SELECT SK_ID_BUREAU,
         COUNTIF(STATUS IN ('0', '1', '2', '3', '4', '5')) AS meses_con_dato,
         COUNTIF(STATUS IN ('1', '2', '3', '4', '5')) AS meses_con_atraso,
         COUNTIF(STATUS IN ('2', '3', '4', '5')) AS meses_atraso_30
  FROM `macro-peru.home_credit_raw.bureau_balance`
  GROUP BY SK_ID_BUREAU
)
-- Paso 2: de créditos a clientes
SELECT
  b.SK_ID_CURR,
  COUNT(*) AS buro_n_creditos,
  COUNTIF(b.CREDIT_ACTIVE = 'Active') AS buro_n_activos,
  ROUND(-MIN(b.DAYS_CREDIT) / 365.25, 1) AS buro_anios_historial,
  ROUND(-MAX(b.DAYS_CREDIT) / 30.4, 1) AS buro_meses_ultimo_credito,
  SUM(IF(b.CREDIT_ACTIVE = 'Active', b.AMT_CREDIT_SUM_DEBT, 0)) AS buro_deuda_activa,
  SAFE_DIVIDE(SUM(IF(b.CREDIT_ACTIVE = 'Active', b.AMT_CREDIT_SUM_DEBT, 0)),
              SUM(IF(b.CREDIT_ACTIVE = 'Active', b.AMT_CREDIT_SUM, 0))) AS buro_uso_credito,
  COUNTIF(b.AMT_CREDIT_SUM_OVERDUE > 0) AS buro_n_con_vencido,
  MAX(b.CREDIT_DAY_OVERDUE) AS buro_max_dias_vencido,
  SAFE_DIVIDE(SUM(bb.meses_con_atraso), SUM(bb.meses_con_dato)) AS buro_pct_meses_atraso,
  SUM(bb.meses_atraso_30) AS buro_meses_atraso_30
FROM `macro-peru.home_credit_raw.bureau` AS b
LEFT JOIN balance_por_credito AS bb ON b.SK_ID_BUREAU = bb.SK_ID_BUREAU
GROUP BY b.SK_ID_CURR;

-- ---------------------------------------------------------------------
-- Control: impago según el historial en el buró
-- Verifica que el LEFT JOIN conserva a todos los clientes de app_limpia.
-- Resultado: sin buró 44 020 clientes (10,12 %); buró sin atraso de más
-- de 30 días 257 125 (7,68 %); con atraso de más de 30 días 6 366 (9,57 %).
-- ---------------------------------------------------------------------

SELECT CASE
         WHEN v.SK_ID_CURR IS NULL THEN '1. Sin buró'
         WHEN v.buro_meses_atraso_30 > 0 THEN '3. Atraso de más de 30 días'
         ELSE '2. Buró sin atraso de más de 30 días'
       END AS grupo,
       COUNT(*) AS clientes,
       ROUND(AVG(a.TARGET) * 100, 2) AS tasa_impago_pct
FROM `macro-peru.home_credit_analytics.app_limpia` AS a
LEFT JOIN `macro-peru.home_credit_analytics.var_bureau` AS v ON a.SK_ID_CURR = v.SK_ID_CURR
GROUP BY grupo
ORDER BY grupo;
