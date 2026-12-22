-- =====================================================================
-- 01_exploracion.sql
-- Exploración inicial de Home Credit Default Risk en BigQuery.
-- Objetivo: medir el desbalance del TARGET, encontrar variables que
-- separan a buenos y malos pagadores, y detectar nulos y valores raros
-- antes de construir las variables del modelo.
-- =====================================================================

-- 1. Tasa de impago general
-- Mide el desbalance de la variable objetivo.
-- Resultado: 24 825 impagos de 307 511 clientes (8,07 %).
SELECT COUNT(*) AS clientes,
       SUM(TARGET) AS impagos,
       ROUND(AVG(TARGET) * 100, 2) AS tasa_impago_pct
FROM `macro-peru.home_credit_raw.application_train`;

-- 2. Impago por tramo de edad
-- DAYS_BIRTH viene en días negativos respecto a la solicitud.
-- Resultado: el impago baja con la edad, de 11,46 % (<30) a 4,92 % (60+).
SELECT CASE
         WHEN -DAYS_BIRTH / 365 < 30 THEN '1. Menos de 30'
         WHEN -DAYS_BIRTH / 365 < 40 THEN '2. 30 a 39'
         WHEN -DAYS_BIRTH / 365 < 50 THEN '3. 40 a 49'
         WHEN -DAYS_BIRTH / 365 < 60 THEN '4. 50 a 59'
         ELSE '5. 60 o más'
       END AS tramo_edad,
       COUNT(*) AS clientes,
       ROUND(AVG(TARGET) * 100, 2) AS tasa_impago_pct
FROM `macro-peru.home_credit_raw.application_train`
GROUP BY tramo_edad
ORDER BY tramo_edad;

-- 3. Impago por tipo de contrato y tipo de ingreso
-- Solo grupos con al menos 100 clientes.
-- Resultado: los préstamos en efectivo son más riesgosos que los
-- revolventes en todos los tipos de ingreso (9,94 % vs 3,27 % en los extremos).
SELECT NAME_CONTRACT_TYPE, NAME_INCOME_TYPE,
       COUNT(*) AS clientes,
       ROUND(AVG(TARGET) * 100, 2) AS tasa_impago_pct
FROM `macro-peru.home_credit_raw.application_train`
GROUP BY NAME_CONTRACT_TYPE, NAME_INCOME_TYPE
HAVING COUNT(*) >= 100
ORDER BY tasa_impago_pct DESC;

-- 4. Porcentaje de nulos en columnas clave
-- Resultado: EXT_SOURCE_1 56,4 %, EXT_SOURCE_3 19,8 %, EXT_SOURCE_2 0,2 %.
-- OWN_CAR_AGE 66 % (nulo = no tiene auto, es información).
SELECT ROUND(COUNTIF(EXT_SOURCE_1 IS NULL) / COUNT(*) * 100, 1) AS ext1_nulos_pct,
       ROUND(COUNTIF(EXT_SOURCE_2 IS NULL) / COUNT(*) * 100, 1) AS ext2_nulos_pct,
       ROUND(COUNTIF(EXT_SOURCE_3 IS NULL) / COUNT(*) * 100, 1) AS ext3_nulos_pct,
       ROUND(COUNTIF(OWN_CAR_AGE IS NULL) / COUNT(*) * 100, 1) AS auto_nulos_pct,
       ROUND(COUNTIF(AMT_ANNUITY IS NULL) / COUNT(*) * 100, 1) AS cuota_nulos_pct
FROM `macro-peru.home_credit_raw.application_train`;

-- 5. Valor anómalo en DAYS_EMPLOYED
-- 365243 días (unos 1 000 años) es un código de "sin empleo".
-- Resultado: 55 374 clientes (18 %), con impago de 5,4 % vs 8,66 % del resto.
-- En la fase 2 se reemplaza por NULL y se crea la variable sin_empleo.
SELECT DAYS_EMPLOYED = 365243 AS sin_empleo,
       COUNT(*) AS clientes,
       ROUND(AVG(TARGET) * 100, 2) AS tasa_impago_pct
FROM `macro-peru.home_credit_raw.application_train`
GROUP BY sin_empleo;

-- 6. Clientes con historial en el buró y en Home Credit
-- Resultado: 249 507 tienen ambos historiales y solo 2 470 ninguno.
-- Sin buró pero con solicitudes previas: impago de 10,29 %, el más alto.
WITH buro AS (SELECT DISTINCT SK_ID_CURR FROM `macro-peru.home_credit_raw.bureau`),
     previas AS (SELECT DISTINCT SK_ID_CURR FROM `macro-peru.home_credit_raw.previous_application`)
SELECT b.SK_ID_CURR IS NOT NULL AS tiene_buro,
       p.SK_ID_CURR IS NOT NULL AS tiene_previa,
       COUNT(*) AS clientes,
       ROUND(AVG(a.TARGET) * 100, 2) AS tasa_impago_pct
FROM `macro-peru.home_credit_raw.application_train` AS a
LEFT JOIN buro AS b ON a.SK_ID_CURR = b.SK_ID_CURR
LEFT JOIN previas AS p ON a.SK_ID_CURR = p.SK_ID_CURR
GROUP BY tiene_buro, tiene_previa
ORDER BY tiene_buro, tiene_previa;

-- 7. Impago por contrato y género, con subtotales (ROLLUP)
-- Resultado: en préstamos en efectivo los hombres incumplen 10,58 %
-- y las mujeres 7,18 %; en revolventes la brecha casi desaparece.
SELECT COALESCE(NAME_CONTRACT_TYPE, 'TOTAL') AS contrato,
       COALESCE(CODE_GENDER, 'Subtotal') AS genero,
       COUNT(*) AS clientes,
       ROUND(AVG(TARGET) * 100, 2) AS tasa_impago_pct
FROM `macro-peru.home_credit_raw.application_train`
GROUP BY ROLLUP(NAME_CONTRACT_TYPE, CODE_GENDER)
ORDER BY contrato, genero;
