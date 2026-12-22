-- =====================================================================
-- 06_tendencia.sql
-- Variables de comportamiento reciente con funciones de ventana.
-- Resultado: home_credit_analytics.var_tendencia
-- =====================================================================

CREATE OR REPLACE TABLE `macro-peru.home_credit_analytics.var_tendencia` AS
WITH previas_ordenadas AS (
  -- Numera las solicitudes de cada cliente de la más reciente a la más antigua
  -- y trae la fecha de la solicitud anterior con LAG
  SELECT SK_ID_CURR, NAME_CONTRACT_STATUS, DAYS_DECISION,
         ROW_NUMBER() OVER (PARTITION BY SK_ID_CURR ORDER BY DAYS_DECISION DESC) AS orden,
         LAG(DAYS_DECISION) OVER (PARTITION BY SK_ID_CURR ORDER BY DAYS_DECISION) AS decision_anterior
  FROM `macro-peru.home_credit_raw.previous_application`
),
resumen_previas AS (
  SELECT SK_ID_CURR,
         MAX(IF(orden = 1 AND NAME_CONTRACT_STATUS = 'Refused', 1, 0)) AS tend_ultima_rechazada,
         AVG(DAYS_DECISION - decision_anterior) AS tend_dias_entre_solicitudes
  FROM previas_ordenadas
  GROUP BY SK_ID_CURR
),
cuotas_por_periodo AS (
  -- % de pagos tarde en los últimos 12 meses frente a antes
  SELECT SK_ID_CURR,
         AVG(IF(DAYS_INSTALMENT >= -365, IF(DAYS_ENTRY_PAYMENT > DAYS_INSTALMENT, 1, 0), NULL)) AS pct_tarde_12m,
         AVG(IF(DAYS_INSTALMENT < -365, IF(DAYS_ENTRY_PAYMENT > DAYS_INSTALMENT, 1, 0), NULL)) AS pct_tarde_antes
  FROM `macro-peru.home_credit_raw.installments_payments`
  GROUP BY SK_ID_CURR
)
SELECT
  COALESCE(p.SK_ID_CURR, c.SK_ID_CURR) AS SK_ID_CURR,
  p.tend_ultima_rechazada,
  p.tend_dias_entre_solicitudes,
  c.pct_tarde_12m AS tend_pct_tarde_12m,
  c.pct_tarde_12m - c.pct_tarde_antes AS tend_cambio_pct_tarde   -- positivo = empeoró
FROM resumen_previas AS p
FULL OUTER JOIN cuotas_por_periodo AS c ON p.SK_ID_CURR = c.SK_ID_CURR;

-- ---------------------------------------------------------------------
-- Control: impago según el resultado de la última solicitud previa
-- Resultado: sin previas 16 454 (5,96 %); última no rechazada 260 963
-- (7,71 %); última rechazada 30 094 (12,37 %).
-- ---------------------------------------------------------------------

SELECT CASE
         WHEN v.tend_ultima_rechazada IS NULL THEN '0. Sin solicitudes previas'
         WHEN v.tend_ultima_rechazada = 1 THEN '2. Última solicitud rechazada'
         ELSE '1. Última solicitud no rechazada'
       END AS ultima_solicitud,
       COUNT(*) AS clientes,
       ROUND(AVG(a.TARGET) * 100, 2) AS tasa_impago_pct
FROM `macro-peru.home_credit_analytics.app_limpia` AS a
LEFT JOIN `macro-peru.home_credit_analytics.var_tendencia` AS v ON a.SK_ID_CURR = v.SK_ID_CURR
GROUP BY ultima_solicitud
ORDER BY ultima_solicitud;
