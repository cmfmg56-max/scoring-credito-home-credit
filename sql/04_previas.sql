-- =====================================================================
-- 04_previas.sql
-- Resume las solicitudes anteriores en Home Credit a una fila por cliente.
-- Resultado: home_credit_analytics.var_previas
-- NAME_CONTRACT_STATUS: Approved, Refused, Canceled, Unused offer.
-- =====================================================================

CREATE OR REPLACE TABLE `macro-peru.home_credit_analytics.var_previas` AS
SELECT
  SK_ID_CURR,
  COUNT(*) AS prev_n_solicitudes,
  COUNTIF(NAME_CONTRACT_STATUS = 'Approved') AS prev_n_aprobadas,
  COUNTIF(NAME_CONTRACT_STATUS = 'Refused') AS prev_n_rechazadas,
  SAFE_DIVIDE(COUNTIF(NAME_CONTRACT_STATUS = 'Refused'), COUNT(*)) AS prev_pct_rechazadas,
  COUNTIF(NAME_CONTRACT_STATUS = 'Refused' AND DAYS_DECISION >= -365) AS prev_rechazadas_12m,
  ROUND(-MAX(DAYS_DECISION) / 30.4, 1) AS prev_meses_ultima_solicitud,
  COUNTIF(NAME_CONTRACT_TYPE = 'Cash loans') AS prev_n_efectivo,
  AVG(IF(NAME_CONTRACT_STATUS = 'Approved', AMT_CREDIT, NULL)) AS prev_monto_prom_aprobado,
  -- Cuánto le dieron frente a lo que pidió (menor a 1 = le recortaron el monto)
  SAFE_DIVIDE(SUM(IF(NAME_CONTRACT_STATUS = 'Approved', AMT_CREDIT, 0)),
              SUM(IF(NAME_CONTRACT_STATUS = 'Approved', AMT_APPLICATION, 0))) AS prev_otorgado_pedido
FROM `macro-peru.home_credit_raw.previous_application`
GROUP BY SK_ID_CURR;

-- ---------------------------------------------------------------------
-- Control: impago según el % de solicitudes previas rechazadas
-- Resultado: sube de forma monótona. Sin previas 16 454 (5,96 %);
-- ningún rechazo 190 763 (7,07 %); menos de 25 % 36 875 (7,8 %);
-- 25 % a 49 % 41 254 (10,51 %); 50 % o más 22 165 (14,17 %).
-- ---------------------------------------------------------------------

SELECT CASE
         WHEN v.SK_ID_CURR IS NULL THEN '0. Sin solicitudes previas'
         WHEN v.prev_pct_rechazadas = 0 THEN '1. Ningún rechazo'
         WHEN v.prev_pct_rechazadas < 0.25 THEN '2. Menos de 25 %'
         WHEN v.prev_pct_rechazadas < 0.50 THEN '3. 25 % a 49 %'
         ELSE '4. 50 % o más'
       END AS rechazos,
       COUNT(*) AS clientes,
       ROUND(AVG(a.TARGET) * 100, 2) AS tasa_impago_pct
FROM `macro-peru.home_credit_analytics.app_limpia` AS a
LEFT JOIN `macro-peru.home_credit_analytics.var_previas` AS v ON a.SK_ID_CURR = v.SK_ID_CURR
GROUP BY rechazos
ORDER BY rechazos;
