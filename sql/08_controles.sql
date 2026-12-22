-- =====================================================================
-- 08_controles.sql
-- Controles de calidad de base_modelo antes del modelo.
-- =====================================================================

SELECT
  COUNT(*) AS filas,                                        -- esperado 307 511
  COUNT(DISTINCT SK_ID_CURR) AS clientes,                   -- esperado 307 511 (sin duplicados por los JOIN)
  ROUND(AVG(TARGET) * 100, 2) AS tasa_impago_pct,           -- esperado 8,07
  COUNTIF(tiene_buro = 0) AS sin_buro,                      -- esperado 44 020
  COUNTIF(tiene_previas = 0) AS sin_previas,                -- esperado 16 454
  COUNTIF(cuotas_n IS NULL) AS sin_cuotas,                  -- esperado 15 868
  MIN(edad) AS edad_min,
  MAX(edad) AS edad_max,
  COUNTIF(cuota_ingreso > 1) AS cuota_mayor_ingreso,        -- casos raros a revisar
  COUNTIF(anios_empleo > edad) AS empleo_mayor_edad         -- esperado 0
FROM `macro-peru.home_credit_analytics.base_modelo`;

-- Resultado: 307 511 filas = clientes (sin duplicados), impago 8,07 %,
-- sin buró 44 020, sin previas 16 454, sin cuotas 15 868, edad entre
-- 20,5 y 69,1, 33 casos de cuota mayor al ingreso (se conservan) y
-- 0 casos de años de empleo mayores a la edad.
