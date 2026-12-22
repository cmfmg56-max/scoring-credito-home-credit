-- =====================================================================
-- 07_base_modelo.sql
-- Une la tabla principal con las variables de historial.
-- Resultado: home_credit_analytics.base_modelo (una fila por cliente).
-- Los clientes sin historial quedan con NULL en esas variables; los
-- indicadores tiene_buro y tiene_previas lo hacen explícito.
-- =====================================================================

CREATE OR REPLACE TABLE `macro-peru.home_credit_analytics.base_modelo` AS
SELECT
  a.*,
  IF(b.SK_ID_CURR IS NULL, 0, 1) AS tiene_buro,
  IF(p.SK_ID_CURR IS NULL, 0, 1) AS tiene_previas,
  b.* EXCEPT (SK_ID_CURR),
  p.* EXCEPT (SK_ID_CURR),
  c.* EXCEPT (SK_ID_CURR),
  t.* EXCEPT (SK_ID_CURR)
FROM `macro-peru.home_credit_analytics.app_limpia` AS a
LEFT JOIN `macro-peru.home_credit_analytics.var_bureau` AS b ON a.SK_ID_CURR = b.SK_ID_CURR
LEFT JOIN `macro-peru.home_credit_analytics.var_previas` AS p ON a.SK_ID_CURR = p.SK_ID_CURR
LEFT JOIN `macro-peru.home_credit_analytics.var_cuotas` AS c ON a.SK_ID_CURR = c.SK_ID_CURR
LEFT JOIN `macro-peru.home_credit_analytics.var_tendencia` AS t ON a.SK_ID_CURR = t.SK_ID_CURR;
