-- =====================================================================
--  TDV CONNECT · Arreglo para XAMPP (MariaDB): "Access denied for user 'svc_springboot'@'localhost'"
--  Ejecutar con root en phpMyAdmin (pestaña Importar), DESPUÉS de los scripts
--  asistente_textil_mariadb.sql y 02_login_fotocheck_springboot_mariadb.sql.
--  Se puede repetir las veces que quieras.
--
--  Qué hace:
--   1. Borra las cuentas ANÓNIMAS de XAMPP (usuario vacío), que le ganan a
--      svc_springboot cuando la app corre en la misma PC.
--   2. Vuelve a crear svc_springboot para %, localhost, 127.0.0.1 y ::1 con la
--      contraseña Svc#Spring2026 (la misma de application.properties).
--   3. Le da EXECUTE directo sobre la API (no depende de que el rol esté activo).
-- =====================================================================
USE asistente_textil;

-- 1. Cuentas anónimas de XAMPP
DROP USER IF EXISTS ''@'localhost';
DROP USER IF EXISTS ''@'127.0.0.1';
DROP USER IF EXISTS ''@'::1';
DROP USER IF EXISTS ''@'%';

-- 2. Cuenta de la app en todos los hosts locales
DROP USER IF EXISTS 'svc_springboot'@'%';
CREATE USER 'svc_springboot'@'%' IDENTIFIED BY 'Svc#Spring2026';
DROP USER IF EXISTS 'svc_springboot'@'localhost';
CREATE USER 'svc_springboot'@'localhost' IDENTIFIED BY 'Svc#Spring2026';
DROP USER IF EXISTS 'svc_springboot'@'127.0.0.1';
CREATE USER 'svc_springboot'@'127.0.0.1' IDENTIFIED BY 'Svc#Spring2026';
DROP USER IF EXISTS 'svc_springboot'@'::1';
CREATE USER 'svc_springboot'@'::1' IDENTIFIED BY 'Svc#Spring2026';

-- 3. Permisos: solo ejecutar la API (mínimo privilegio)
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_credencial TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_registrar_acceso TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_avance_pedido TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_mis_accesos TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_resumen TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_ordenes TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_procedimientos TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_incidencias TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_buscar_procedimiento TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_consultar_pedido TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_tipos_incidencia TO 'svc_springboot'@'%';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_registrar_incidencia TO 'svc_springboot'@'%';

GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_credencial TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_registrar_acceso TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_avance_pedido TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_mis_accesos TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_resumen TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_ordenes TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_procedimientos TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_incidencias TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_buscar_procedimiento TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_consultar_pedido TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_tipos_incidencia TO 'svc_springboot'@'localhost';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_registrar_incidencia TO 'svc_springboot'@'localhost';

GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_credencial TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_registrar_acceso TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_avance_pedido TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_mis_accesos TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_resumen TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_ordenes TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_procedimientos TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_incidencias TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_buscar_procedimiento TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_consultar_pedido TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_tipos_incidencia TO 'svc_springboot'@'127.0.0.1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_registrar_incidencia TO 'svc_springboot'@'127.0.0.1';

GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_credencial TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_registrar_acceso TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_avance_pedido TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_web_mis_accesos TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_resumen TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_ordenes TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_procedimientos TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_incidencias TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_buscar_procedimiento TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_consultar_pedido TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_tipos_incidencia TO 'svc_springboot'@'::1';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_registrar_incidencia TO 'svc_springboot'@'::1';

FLUSH PRIVILEGES;

-- Verificación: deben salir 4 filas de svc_springboot y NINGUNA con usuario vacío.
SELECT User AS usuario, Host AS host FROM mysql.user WHERE User IN ('svc_springboot', '') ORDER BY User, Host;
