-- =====================================================================
-- 02_app_limpia.sql
-- Limpia application_train y crea variables derivadas.
-- Resultado: home_credit_analytics.app_limpia (una fila por cliente).
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS `macro-peru.home_credit_analytics`
OPTIONS (location = 'US');

CREATE OR REPLACE TABLE `macro-peru.home_credit_analytics.app_limpia` AS
SELECT
  SK_ID_CURR,
  TARGET,

  -- Producto y perfil
  NAME_CONTRACT_TYPE AS tipo_contrato,
  NULLIF(CODE_GENDER, 'XNA') AS genero,         -- solo para análisis, no entra al score
  NAME_INCOME_TYPE AS tipo_ingreso,
  NAME_EDUCATION_TYPE AS educacion,
  NAME_FAMILY_STATUS AS estado_civil,
  NAME_HOUSING_TYPE AS vivienda,
  OCCUPATION_TYPE AS ocupacion,
  CNT_CHILDREN AS n_hijos,
  REGION_RATING_CLIENT AS calificacion_region,
  IF(FLAG_OWN_CAR = 'Y', 1, 0) AS tiene_auto,
  IF(FLAG_OWN_REALTY = 'Y', 1, 0) AS tiene_inmueble,

  -- Edad y empleo (los días vienen negativos respecto a la solicitud)
  ROUND(-DAYS_BIRTH / 365.25, 1) AS edad,
  IF(DAYS_EMPLOYED = 365243, 1, 0) AS sin_empleo,
  IF(DAYS_EMPLOYED = 365243, NULL, ROUND(-DAYS_EMPLOYED / 365.25, 1)) AS anios_empleo,

  -- Montos
  AMT_INCOME_TOTAL AS ingreso,
  AMT_CREDIT AS monto_credito,
  AMT_ANNUITY AS cuota,

  -- Ratios de capacidad de pago
  SAFE_DIVIDE(AMT_ANNUITY, AMT_INCOME_TOTAL) AS cuota_ingreso,
  SAFE_DIVIDE(AMT_CREDIT, AMT_INCOME_TOTAL) AS credito_ingreso,
  SAFE_DIVIDE(AMT_CREDIT, AMT_GOODS_PRICE) AS credito_valor_bien,
  SAFE_DIVIDE(AMT_CREDIT, AMT_ANNUITY) AS n_cuotas_aprox,
  SAFE_DIVIDE(AMT_INCOME_TOTAL, CNT_FAM_MEMBERS) AS ingreso_per_capita,

  -- Puntajes externos y su promedio (ignora los nulos)
  EXT_SOURCE_1 AS ext_source_1,
  EXT_SOURCE_2 AS ext_source_2,
  EXT_SOURCE_3 AS ext_source_3,
  SAFE_DIVIDE(
    IFNULL(EXT_SOURCE_1, 0) + IFNULL(EXT_SOURCE_2, 0) + IFNULL(EXT_SOURCE_3, 0),
    IF(EXT_SOURCE_1 IS NULL, 0, 1) + IF(EXT_SOURCE_2 IS NULL, 0, 1) + IF(EXT_SOURCE_3 IS NULL, 0, 1)
  ) AS ext_source_prom
FROM `macro-peru.home_credit_raw.application_train`;

-- ---------------------------------------------------------------------
-- Control de calidad de app_limpia
-- Verifica una fila por cliente, que la tasa de impago no cambió y que
-- el 365243 pasó a NULL.
-- Resultado: 307 511 filas y clientes, impago 8,07 %, 55 374 con empleo
-- nulo, cuota/ingreso promedio 0,181 y 172 clientes sin ningún EXT_SOURCE.
-- ---------------------------------------------------------------------

SELECT COUNT(*) AS filas,
       COUNT(DISTINCT SK_ID_CURR) AS clientes,
       ROUND(AVG(TARGET) * 100, 2) AS tasa_impago_pct,
       COUNTIF(anios_empleo IS NULL) AS empleo_nulo,
       ROUND(AVG(cuota_ingreso), 3) AS cuota_ingreso_prom,
       COUNTIF(ext_source_prom IS NULL) AS sin_ningun_ext
FROM `macro-peru.home_credit_analytics.app_limpia`;
