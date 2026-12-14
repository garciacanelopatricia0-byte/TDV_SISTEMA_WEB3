-- =====================================================================
--  HACKATHON UAI 2026 · Equipo TriMeeger · Categoría II Web Developer
--  TDV CONNECT · Extensión de la BD asistente_textil para la app web
--  Spring Boot: login por FOTOCHECK (código de barras) + usuario/contraseña.
--
--  Versión MariaDB 10.4+ (XAMPP / phpMyAdmin).
--  Importar COMPLETO con root, DESPUÉS de asistente_textil_mariadb.sql (versión con
--  usuario_app.codigo_fotocheck y tabla acceso_app). La BD es la MISMA que
--  usa la app de Google Apps Script: ambas registran en acceso_app.
--
--  Qué agrega:
--   1. usuario_app: usuario y password_hash (BCrypt) para el acceso de respaldo.
--   2. acceso_app: método PASSWORD, resultado SALIDA, motivo, IP y navegador.
--   3. auditoria.origen admite 'SPRING_BOOT'; sp_auditar reconoce svc_springboot.
--   4. API sp_web_* (la app web NO ve tablas, solo ejecuta procedimientos).
--   5. Cuenta svc_springboot con mínimo privilegio.
--   6. Usuario y contraseña de demostración para 5 trabajadores simulados.
-- =====================================================================
SET NAMES utf8mb4;
USE asistente_textil;

-- ---------------------------------------------------------------------
-- 1. Credencial de respaldo (el fotocheck ya existe en usuario_app)
-- ---------------------------------------------------------------------
ALTER TABLE usuario_app
  ADD COLUMN usuario       VARCHAR(40)  NULL UNIQUE AFTER email,
  ADD COLUMN password_hash VARCHAR(100) NULL AFTER usuario;           -- BCrypt, nunca texto plano

-- ---------------------------------------------------------------------
-- 2. Bitácora de accesos compartida (acceso_app): se amplía, no se duplica
-- ---------------------------------------------------------------------
ALTER TABLE acceso_app
  MODIFY metodo    ENUM('CAMARA','LECTOR','MANUAL','PASSWORD') NOT NULL,
  MODIFY resultado ENUM('ACEPTADO','RECHAZADO','SALIDA') NOT NULL,
  ADD COLUMN motivo VARCHAR(120) NULL AFTER resultado,
  ADD COLUMN ip     VARCHAR(45)  NULL AFTER motivo,
  ADD COLUMN agente VARCHAR(255) NULL AFTER ip,
  ADD KEY ix_acc_usr (id_usuario, fecha);

-- ---------------------------------------------------------------------
-- 3. Auditoría: nuevo origen SPRING_BOOT
-- ---------------------------------------------------------------------
ALTER TABLE auditoria
  MODIFY origen ENUM('WORKBENCH','APPS_SCRIPT','SPRING_BOOT') NOT NULL;

DROP PROCEDURE IF EXISTS sp_auditar;
DELIMITER $$
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_auditar(
  IN p_tabla VARCHAR(40), IN p_op VARCHAR(6), IN p_id VARCHAR(40),
  IN p_antes JSON, IN p_despues JSON)
  SQL SECURITY DEFINER
BEGIN
  DECLARE v_prev   CHAR(64);
  DECLARE v_fecha  DATETIME(6) DEFAULT NOW(6);
  DECLARE v_user   VARCHAR(100) DEFAULT USER();          -- cuenta REAL de la sesión
  DECLARE v_origen VARCHAR(12);
  DECLARE v_app    VARCHAR(120);

  SET v_origen = CASE SUBSTRING_INDEX(v_user,'@',1)
                   WHEN 'svc_appscript'  THEN 'APPS_SCRIPT'
                   WHEN 'svc_springboot' THEN 'SPRING_BOOT'
                   ELSE 'WORKBENCH' END;
  -- El trabajador solo se acepta si la sesión es de una cuenta de servicio
  SET v_app = IF(v_origen <> 'WORKBENCH', @app_usuario, NULL);

  SELECT hash_actual INTO v_prev FROM auditoria ORDER BY id_auditoria DESC LIMIT 1 FOR UPDATE;

  INSERT INTO auditoria (tabla, operacion, id_registro, datos_antes, datos_despues,
                         usuario_bd, usuario_app, origen, id_conexion, fecha,
                         hash_anterior, hash_actual)
  VALUES (p_tabla, p_op, p_id, p_antes, p_despues, v_user, v_app, v_origen,
          CONNECTION_ID(), v_fecha, v_prev,
          SHA2(CONCAT_WS('|', IFNULL(v_prev,'GENESIS'), p_tabla, p_op, p_id,
                         IFNULL(CAST(p_antes AS CHAR),''), IFNULL(CAST(p_despues AS CHAR),''),
                         v_user, IFNULL(v_app,''), v_origen,
                         DATE_FORMAT(v_fecha,'%Y-%m-%d %H:%i:%s.%f')), 256));
END$$

-- Triggers: usuario_app incluye el usuario (NUNCA el hash); acceso_app incluye motivo e IP
DROP TRIGGER IF EXISTS trg_usuario_app_ins$$
DROP TRIGGER IF EXISTS trg_usuario_app_upd$$
DROP TRIGGER IF EXISTS trg_usuario_app_del$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_usuario_app_ins AFTER INSERT ON usuario_app FOR EACH ROW
  CALL sp_auditar('usuario_app','INSERT',NEW.id_usuario, NULL,
    JSON_OBJECT('id_usuario',NEW.id_usuario,'codigo_fotocheck',NEW.codigo_fotocheck,'email',NEW.email,'usuario',NEW.usuario,
                'nombre',NEW.nombre,'perfil',NEW.perfil,'id_area',NEW.id_area,'activo',NEW.activo,
                'tiene_password', NEW.password_hash IS NOT NULL))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_usuario_app_upd AFTER UPDATE ON usuario_app FOR EACH ROW
  CALL sp_auditar('usuario_app','UPDATE',NEW.id_usuario,
    JSON_OBJECT('id_usuario',OLD.id_usuario,'codigo_fotocheck',OLD.codigo_fotocheck,'email',OLD.email,'usuario',OLD.usuario,
                'nombre',OLD.nombre,'perfil',OLD.perfil,'id_area',OLD.id_area,'activo',OLD.activo),
    JSON_OBJECT('id_usuario',NEW.id_usuario,'codigo_fotocheck',NEW.codigo_fotocheck,'email',NEW.email,'usuario',NEW.usuario,
                'nombre',NEW.nombre,'perfil',NEW.perfil,'id_area',NEW.id_area,'activo',NEW.activo,
                'cambio_password', NOT (OLD.password_hash <=> NEW.password_hash)))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_usuario_app_del AFTER DELETE ON usuario_app FOR EACH ROW
  CALL sp_auditar('usuario_app','DELETE',OLD.id_usuario,
    JSON_OBJECT('id_usuario',OLD.id_usuario,'codigo_fotocheck',OLD.codigo_fotocheck,'email',OLD.email,'usuario',OLD.usuario,
                'nombre',OLD.nombre,'perfil',OLD.perfil,'id_area',OLD.id_area,'activo',OLD.activo), NULL)$$

DROP TRIGGER IF EXISTS trg_acceso_app_ins$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_acceso_app_ins AFTER INSERT ON acceso_app FOR EACH ROW
  CALL sp_auditar('acceso_app','INSERT',NEW.id_acceso, NULL,
    JSON_OBJECT('id_acceso',NEW.id_acceso,'id_usuario',NEW.id_usuario,'codigo_leido',NEW.codigo_leido,'metodo',NEW.metodo,
                'resultado',NEW.resultado,'motivo',NEW.motivo,'ip',NEW.ip,'fecha',NEW.fecha))$$

-- ---------------------------------------------------------------------
-- 4. API para la aplicación web Spring Boot
-- ---------------------------------------------------------------------

-- Devuelve la credencial del trabajador según el método de acceso.
-- FOTOCHECK: por código del fotocheck. PASSWORD: por usuario o correo.
-- fallos_recientes = rechazos de los últimos 15 min después del último ingreso (bloqueo temporal).
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_web_credencial(
  IN p_metodo VARCHAR(10), IN p_identificador VARCHAR(120))
  SQL SECURITY DEFINER READS SQL DATA
BEGIN
  DECLARE v_id VARCHAR(120) DEFAULT LOWER(TRIM(p_identificador));
  SELECT u.id_usuario, u.codigo_fotocheck, u.email, u.usuario, u.nombre, u.perfil,
         a.nombre AS area, u.activo, u.password_hash,
         (SELECT COUNT(*) FROM acceso_app s
           WHERE s.id_usuario = u.id_usuario AND s.resultado = 'RECHAZADO'
             AND s.fecha > NOW() - INTERVAL 15 MINUTE
             AND s.id_acceso > IFNULL((SELECT MAX(s2.id_acceso) FROM acceso_app s2
                                        WHERE s2.id_usuario = u.id_usuario AND s2.resultado = 'ACEPTADO'), 0)
         ) AS fallos_recientes
    FROM usuario_app u JOIN area a ON a.id_area = u.id_area
   WHERE (p_metodo = 'FOTOCHECK' AND LOWER(u.codigo_fotocheck) = v_id)
      OR (p_metodo = 'PASSWORD'  AND (LOWER(u.usuario) = v_id OR u.email = v_id))
   LIMIT 1;
END$$

-- Registra ingreso aceptado, rechazado o salida en acceso_app (el trigger lo audita).
-- p_metodo: CAMARA | LECTOR | MANUAL (fotocheck) o PASSWORD.
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_web_registrar_acceso(
  IN p_metodo VARCHAR(10), IN p_identificador VARCHAR(120), IN p_resultado VARCHAR(10),
  IN p_motivo VARCHAR(120), IN p_ip VARCHAR(45), IN p_agente VARCHAR(255))
  SQL SECURITY DEFINER
BEGIN
  DECLARE v_id VARCHAR(120) DEFAULT LOWER(TRIM(p_identificador));
  DECLARE v_usr INT UNSIGNED DEFAULT NULL; DECLARE v_etq VARCHAR(120) DEFAULT NULL;
  SELECT id_usuario, LEFT(CONCAT(codigo_fotocheck, ' · ', nombre), 120) INTO v_usr, v_etq
    FROM usuario_app
   WHERE LOWER(codigo_fotocheck) = v_id OR LOWER(usuario) = v_id OR email = v_id LIMIT 1;
  SET @app_usuario = IFNULL(v_etq, LEFT(CONCAT('NO REGISTRADO · ', UPPER(TRIM(p_identificador))), 120));
  INSERT INTO acceso_app (id_usuario, codigo_leido, metodo, resultado, motivo, ip, agente)
  VALUES (v_usr, LEFT(TRIM(p_identificador), 40), p_metodo, p_resultado, p_motivo, p_ip, LEFT(p_agente, 255));
  SELECT LAST_INSERT_ID() AS id_acceso;
END$$

-- Seguimiento: línea de tiempo del pedido por las áreas del flujo productivo
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_web_avance_pedido(
  IN p_usuario VARCHAR(120), IN p_codigo VARCHAR(20))
  SQL SECURITY DEFINER READS SQL DATA
BEGIN
  DECLARE v_usr INT UNSIGNED; DECLARE v_ped INT UNSIGNED DEFAULT NULL;
  DECLARE v_actual TINYINT UNSIGNED; DECLARE v_orden_actual TINYINT UNSIGNED;
  SET v_usr = fn_id_usuario_app(p_usuario);
  SELECT p.id_pedido, p.id_area_actual, a.orden_proceso INTO v_ped, v_actual, v_orden_actual
    FROM pedido p JOIN area a ON a.id_area = p.id_area_actual WHERE p.codigo = UPPER(TRIM(p_codigo));
  SELECT a.orden_proceso, a.nombre AS area,
         (SELECT MAX(pa.avance_pct) FROM pedido_avance pa WHERE pa.id_pedido = v_ped AND pa.id_area = a.id_area) AS avance_pct,
         (SELECT pa.observacion FROM pedido_avance pa WHERE pa.id_pedido = v_ped AND pa.id_area = a.id_area
           ORDER BY pa.registrado_en DESC, pa.id_avance DESC LIMIT 1) AS observacion,
         (SELECT MAX(pa.registrado_en) FROM pedido_avance pa WHERE pa.id_pedido = v_ped AND pa.id_area = a.id_area) AS fecha,
         CASE WHEN a.id_area = v_actual THEN 'ACTUAL'
              WHEN a.orden_proceso < v_orden_actual THEN 'COMPLETADA'
              ELSE 'PENDIENTE' END AS etapa
    FROM area a
   WHERE v_ped IS NOT NULL
     AND a.orden_proceso < 95                                   -- solo áreas del flujo productivo
     AND (a.orden_proceso >= 10 OR EXISTS (SELECT 1 FROM pedido_avance pa WHERE pa.id_pedido = v_ped AND pa.id_area = a.id_area))
   ORDER BY a.orden_proceso;
END$$

-- Últimos accesos del propio trabajador (transparencia)
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_web_mis_accesos(IN p_usuario VARCHAR(120))
  SQL SECURITY DEFINER READS SQL DATA
BEGIN
  DECLARE v_usr INT UNSIGNED;
  SET v_usr = fn_id_usuario_app(p_usuario);
  SELECT metodo, resultado, motivo, ip, fecha FROM acceso_app
   WHERE id_usuario = v_usr ORDER BY id_acceso DESC LIMIT 8;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 5. Cuenta de servicio de la app web (solo EXECUTE de su API)
-- ---------------------------------------------------------------------
DROP ROLE IF EXISTS 'rol_springboot';
CREATE ROLE 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_credencial            TO 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_registrar_acceso      TO 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_avance_pedido         TO 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_mis_accesos           TO 'rol_springboot';
-- Módulos del operario: misma API que la app de Apps Script
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_resumen               TO 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_ordenes           TO 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_procedimientos TO 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_incidencias       TO 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_buscar_procedimiento  TO 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_consultar_pedido      TO 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_tipos_incidencia TO 'rol_springboot';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_registrar_incidencia  TO 'rol_springboot';

DROP USER IF EXISTS 'svc_springboot'@'%', 'svc_springboot'@'localhost', 'svc_springboot'@'127.0.0.1';
CREATE USER 'svc_springboot'@'%' IDENTIFIED BY 'Svc#Spring2026';   -- CAMBIAR antes de usar
  -- MariaDB no tiene FAILED_LOGIN_ATTEMPTS por cuenta: el bloqueo por intentos
  -- fallidos se configura en el servidor (ver nota al final del archivo).
-- XAMPP trae una cuenta anónima ''@'localhost' que "gana" a 'svc_springboot'@'%'
-- cuando la app corre en la misma PC (Access denied). Se crea la cuenta también
-- para localhost y 127.0.0.1 para que siempre se use la correcta.
CREATE USER 'svc_springboot'@'localhost' IDENTIFIED BY 'Svc#Spring2026';
CREATE USER 'svc_springboot'@'127.0.0.1' IDENTIFIED BY 'Svc#Spring2026';
GRANT 'rol_springboot' TO 'svc_springboot'@'%';
GRANT 'rol_springboot' TO 'svc_springboot'@'localhost';
GRANT 'rol_springboot' TO 'svc_springboot'@'127.0.0.1';
SET DEFAULT ROLE 'rol_springboot' FOR 'svc_springboot'@'%';
SET DEFAULT ROLE 'rol_springboot' FOR 'svc_springboot'@'localhost';
SET DEFAULT ROLE 'rol_springboot' FOR 'svc_springboot'@'127.0.0.1';
FLUSH PRIVILEGES;

-- ---------------------------------------------------------------------
-- 6. Datos simulados: usuario de respaldo para 5 trabajadores.
--    Todos ingresan con su fotocheck; contraseña demo: Tdv#2026 (hash BCrypt)
-- ---------------------------------------------------------------------
SET @demo_hash = '$2a$10$TNyU0uU303oAXLX7Wq2vj.MCW/OOS51VyLYB3mu6/ACAPq7P35Rli';
UPDATE usuario_app SET usuario = 'cquispe',  password_hash = @demo_hash WHERE codigo_fotocheck = 'TDV-000101';
UPDATE usuario_app SET usuario = 'mhuaman',  password_hash = @demo_hash WHERE codigo_fotocheck = 'TDV-000102';
UPDATE usuario_app SET usuario = 'lcahua',   password_hash = @demo_hash WHERE codigo_fotocheck = 'TDV-000103';
UPDATE usuario_app SET usuario = 'rtasayco', password_hash = @demo_hash WHERE codigo_fotocheck = 'TDV-000201';
UPDATE usuario_app SET usuario = 'jpachas',  password_hash = @demo_hash WHERE codigo_fotocheck = 'TDV-000202';

-- =====================================================================
-- NOTA MariaDB: bloqueo por intentos fallidos (equivale a FAILED_LOGIN_ATTEMPTS)
--  En XAMPP > MySQL > Config > my.ini, sección [mysqld], agregar:
--      max_password_errors = 5
--  Al llegar a 5 errores la cuenta queda bloqueada hasta que root ejecute
--  FLUSH PRIVILEGES. No se aplica aquí porque afecta a TODAS las cuentas.
-- =====================================================================
