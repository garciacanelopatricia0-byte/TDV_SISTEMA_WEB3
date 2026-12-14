-- =====================================================================
--  HACKATHON UAI 2026 · Equipo TriMeeger · TDV CONNECT
--  TDV_SISTEMA_WEB · ARCHIVO ÚNICO para XAMPP (MariaDB 10.4+) · importar UNA sola vez con root
--  en phpMyAdmin > Importar (sin elegir ninguna base). Se puede repetir:
--  borra y vuelve a crear las dos bases.
--
--  PARTE 1 · Base asistente_textil (la que usa la app Spring Boot y Apps Script)
--     1.1 Tablas, auditoría con cadena SHA-256, triggers, API sp_app_*, roles,
--         cuentas y ~50 datos simulados por tabla.
--     1.2 Login por fotocheck y contraseña (sp_web_*, cuenta svc_springboot).
--     1.3 Arreglo XAMPP: quita cuentas anónimas y deja svc_springboot listo.
--  PARTE 2 · Base tdv_connect (diseño TDV_Connect_Base_Definitiva: subetapas,
--     asignaciones, validaciones, credenciales y auditoría encadenada).
-- =====================================================================

-- #####################################################################
-- PARTE 1.1 · asistente_textil
-- #####################################################################
-- =====================================================================
--  HACKATHON UAI 2026 · Equipo TriMeeger · Categoría II Web Developer
--  Asistente operativo textil (reto Textil del Valle SA BIC)
--  Versión MariaDB 10.4+ (XAMPP / phpMyAdmin) con trazabilidad total
--  Importar COMPLETO desde phpMyAdmin > Importar, con la cuenta root.
--  Cambios frente a la versión MySQL 8: sin FAILED_LOGIN_ATTEMPTS, roles
--  creados uno por uno, SET DEFAULT ROLE por cuenta y 'importado_por' se
--  llena con un trigger. Tablas, auditoría, triggers y datos son iguales.
-- =====================================================================
SET NAMES utf8mb4;
DROP DATABASE IF EXISTS asistente_textil;
CREATE DATABASE asistente_textil CHARACTER SET utf8mb4 COLLATE utf8mb4_spanish_ci;
USE asistente_textil;

-- ---------------------------------------------------------------------
-- 0. Cuenta propietaria (DEFINER). Bloqueada: nadie inicia sesión con
--    ella; solo es "dueña" de triggers y procedimientos.
-- ---------------------------------------------------------------------
DROP USER IF EXISTS 'owner_textil'@'localhost';
CREATE USER 'owner_textil'@'localhost' IDENTIFIED BY 'NoSeUsa#2026!' ACCOUNT LOCK;
GRANT ALL PRIVILEGES ON asistente_textil.* TO 'owner_textil'@'localhost';

-- ---------------------------------------------------------------------
-- 1. CATÁLOGOS
-- ---------------------------------------------------------------------
CREATE TABLE area (
  id_area      TINYINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  nombre       VARCHAR(40) NOT NULL UNIQUE,          -- Tejeduría, Tintorería, ...
  orden_proceso TINYINT UNSIGNED NOT NULL UNIQUE      -- secuencia en la planta
) ENGINE=InnoDB;

CREATE TABLE rol_responsable (                        -- matriz de responsables (RF03)
  id_rol       SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  nombre       VARCHAR(60) NOT NULL UNIQUE,           -- "Jefe de Tintorería"
  id_area      TINYINT UNSIGNED NULL,
  es_jefe_area BOOLEAN NOT NULL DEFAULT FALSE,
  contacto     VARCHAR(100) NOT NULL,                 -- anexo / correo del puesto
  CONSTRAINT fk_rol_area FOREIGN KEY (id_area) REFERENCES area(id_area)
) ENGINE=InnoDB;

CREATE TABLE usuario_app (                            -- operarios y supervisores (formularios)
  id_usuario   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  codigo_fotocheck VARCHAR(20) NOT NULL UNIQUE,       -- código de barras del fotocheck (TDV-NNNNNN)
  email        VARCHAR(120) NULL UNIQUE,              -- opcional: no todo operario tiene correo
  nombre       VARCHAR(100) NOT NULL,
  perfil       ENUM('OPERARIO','SUPERVISOR') NOT NULL,
  id_area      TINYINT UNSIGNED NOT NULL,
  activo       BOOLEAN NOT NULL DEFAULT TRUE,
  creado_en    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_usr_area FOREIGN KEY (id_area) REFERENCES area(id_area),
  CONSTRAINT ck_usr_fotocheck CHECK (codigo_fotocheck REGEXP '^TDV-[0-9]{6}$')
) ENGINE=InnoDB;

-- Registro de ingresos a la aplicación por fotocheck (aceptados y rechazados)
CREATE TABLE acceso_app (
  id_acceso    BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  id_usuario   INT UNSIGNED NULL,                     -- NULL si el código no existe
  codigo_leido VARCHAR(40) NOT NULL,
  metodo       ENUM('CAMARA','LECTOR','MANUAL') NOT NULL,
  resultado    ENUM('ACEPTADO','RECHAZADO') NOT NULL,
  fecha        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_acc_usr FOREIGN KEY (id_usuario) REFERENCES usuario_app(id_usuario),
  KEY ix_acc_fecha (fecha)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2. CONOCIMIENTO (RF01, RF04)
-- ---------------------------------------------------------------------
CREATE TABLE fuente_documento (
  id_fuente    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  titulo       VARCHAR(150) NOT NULL,
  tipo         ENUM('INSTRUCTIVO','MANUAL','FICHA_TECNICA','POLITICA','SISTEMA') NOT NULL,
  version      VARCHAR(10) NOT NULL,
  fecha_publicacion DATE NOT NULL,
  ubicacion    VARCHAR(255) NULL,                     -- ruta o URL del documento
  UNIQUE KEY uq_fuente_version (titulo, version)
) ENGINE=InnoDB;

-- Palabras vacías en español para la búsqueda en lenguaje natural (RF01).
-- Se aplican al crear el índice FULLTEXT de procedimiento.
CREATE TABLE stopwords_es (value VARCHAR(30) NOT NULL) ENGINE=InnoDB;
INSERT INTO stopwords_es VALUES ('a'),('al'),('ante'),('como'),('con'),('cual'),('cuál'),('cuando'),('de'),('del'),('donde'),('dónde'),('el'),('ella'),('en'),('es'),('esta'),('este'),('hay'),('la'),('las'),('lo'),('los'),('me'),('mi'),('para'),('por'),('que'),('qué'),('se'),('si'),('sin'),('su'),('sus'),('un'),('una'),('uno'),('y'),('o'),('le'),('les'),('hacer'),('hago'),('debo'),('puedo'),('cómo'),('como'),('son'),('está'),('tengo'),('qu'),('nos');
SET SESSION innodb_ft_user_stopword_table = 'asistente_textil/stopwords_es';

CREATE TABLE procedimiento (
  id_procedimiento INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  codigo       VARCHAR(20) NOT NULL UNIQUE,           -- PRO-TIN-001
  titulo       VARCHAR(150) NOT NULL,
  id_area      TINYINT UNSIGNED NOT NULL,
  contenido    TEXT NOT NULL,
  palabras_clave VARCHAR(255) NOT NULL,
  id_fuente    INT UNSIGNED NOT NULL,
  version      VARCHAR(10) NOT NULL,
  fecha_vigencia DATE NOT NULL,
  estado       ENUM('VIGENTE','OBSOLETO') NOT NULL DEFAULT 'VIGENTE',
  CONSTRAINT fk_proc_area   FOREIGN KEY (id_area)   REFERENCES area(id_area),
  CONSTRAINT fk_proc_fuente FOREIGN KEY (id_fuente) REFERENCES fuente_documento(id_fuente),
  FULLTEXT KEY ft_proc (titulo, contenido, palabras_clave)   -- búsqueda en lenguaje natural
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3. PRODUCCIÓN (RF02)
-- ---------------------------------------------------------------------
CREATE TABLE pedido (
  id_pedido    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  codigo       VARCHAR(20) NOT NULL UNIQUE,           -- PED-2026-0001
  cliente      VARCHAR(100) NOT NULL,
  prenda       VARCHAR(100) NOT NULL,
  cantidad     INT UNSIGNED NOT NULL,
  fecha_entrega DATE NOT NULL,
  id_area_actual TINYINT UNSIGNED NOT NULL,           -- ubicación actual
  avance_pct   DECIMAL(5,2) NOT NULL DEFAULT 0,
  estado       ENUM('PROGRAMADO','EN_PROCESO','DETENIDO','TERMINADO','DESPACHADO') NOT NULL DEFAULT 'PROGRAMADO',
  id_fuente    INT UNSIGNED NOT NULL,                 -- sistema de donde proviene el dato
  actualizado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_ped_area   FOREIGN KEY (id_area_actual) REFERENCES area(id_area),
  CONSTRAINT fk_ped_fuente FOREIGN KEY (id_fuente) REFERENCES fuente_documento(id_fuente),
  CONSTRAINT ck_ped_avance CHECK (avance_pct BETWEEN 0 AND 100),
  CONSTRAINT ck_ped_cant   CHECK (cantidad > 0)
) ENGINE=InnoDB;

CREATE TABLE pedido_avance (                          -- historial de avance por área
  id_avance    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  id_pedido    INT UNSIGNED NOT NULL,
  id_area      TINYINT UNSIGNED NOT NULL,
  avance_pct   DECIMAL(5,2) NOT NULL,
  observacion  VARCHAR(255) NULL,
  registrado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_av_pedido FOREIGN KEY (id_pedido) REFERENCES pedido(id_pedido),
  CONSTRAINT fk_av_area   FOREIGN KEY (id_area)   REFERENCES area(id_area),
  CONSTRAINT ck_av_pct CHECK (avance_pct BETWEEN 0 AND 100)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 4. INCIDENCIAS Y CONSULTAS (RF03, RF05, RN03)
-- ---------------------------------------------------------------------
CREATE TABLE tipo_incidencia (                        -- matriz incidencia -> responsable
  id_tipo      SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  nombre       VARCHAR(80) NOT NULL UNIQUE,
  descripcion  VARCHAR(255) NOT NULL,
  criticidad   ENUM('BAJA','MEDIA','ALTA','CRITICA') NOT NULL,
  id_rol       SMALLINT UNSIGNED NOT NULL,
  CONSTRAINT fk_tipo_rol FOREIGN KEY (id_rol) REFERENCES rol_responsable(id_rol)
) ENGINE=InnoDB;

CREATE TABLE incidencia (
  id_incidencia INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  id_usuario   INT UNSIGNED NOT NULL,
  id_tipo      SMALLINT UNSIGNED NOT NULL,
  id_pedido    INT UNSIGNED NULL,
  descripcion  VARCHAR(500) NOT NULL,
  estado       ENUM('REGISTRADA','DERIVADA','EN_ATENCION','CERRADA') NOT NULL DEFAULT 'DERIVADA',
  registrada_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_inc_usr    FOREIGN KEY (id_usuario) REFERENCES usuario_app(id_usuario),
  CONSTRAINT fk_inc_tipo   FOREIGN KEY (id_tipo)    REFERENCES tipo_incidencia(id_tipo),
  CONSTRAINT fk_inc_pedido FOREIGN KEY (id_pedido)  REFERENCES pedido(id_pedido)
) ENGINE=InnoDB;

CREATE TABLE consulta (                               -- bitácora de preguntas del formulario
  id_consulta  BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  id_usuario   INT UNSIGNED NOT NULL,
  tipo         ENUM('PROCEDIMIENTO','PEDIDO','INCIDENCIA') NOT NULL,
  texto        VARCHAR(500) NOT NULL,
  respondida   BOOLEAN NOT NULL,                      -- FALSE = sin respuesta (RF05)
  id_procedimiento INT UNSIGNED NULL,
  id_pedido    INT UNSIGNED NULL,
  id_rol_derivado SMALLINT UNSIGNED NULL,             -- a quién se orientó
  realizada_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_con_usr  FOREIGN KEY (id_usuario)       REFERENCES usuario_app(id_usuario),
  CONSTRAINT fk_con_proc FOREIGN KEY (id_procedimiento) REFERENCES procedimiento(id_procedimiento),
  CONSTRAINT fk_con_ped  FOREIGN KEY (id_pedido)        REFERENCES pedido(id_pedido),
  CONSTRAINT fk_con_rol  FOREIGN KEY (id_rol_derivado)  REFERENCES rol_responsable(id_rol)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5. AUDITORÍA (RN01): una fila por cada INSERT / UPDATE / DELETE
--    Encadenada con SHA-256: si alguien borra o altera una fila, la
--    cadena se rompe y sp_verificar_auditoria lo detecta.
-- ---------------------------------------------------------------------
CREATE TABLE auditoria (
  id_auditoria BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  tabla        VARCHAR(40) NOT NULL,
  operacion    ENUM('INSERT','UPDATE','DELETE') NOT NULL,
  id_registro  VARCHAR(40) NOT NULL,
  datos_antes  JSON NULL,
  datos_despues JSON NULL,
  usuario_bd   VARCHAR(100) NOT NULL,   -- USER(): cuenta real que inició sesión (no falsificable)
  usuario_app  VARCHAR(120) NULL,       -- correo del formulario (solo vía Apps Script)
  origen       ENUM('WORKBENCH','APPS_SCRIPT') NOT NULL,
  id_conexion  BIGINT UNSIGNED NOT NULL,-- CONNECTION_ID(): agrupa la sesión
  fecha        DATETIME(6) NOT NULL,
  hash_anterior CHAR(64) NULL,
  hash_actual  CHAR(64) NOT NULL,
  KEY ix_aud_tabla (tabla, id_registro),
  KEY ix_aud_usuario (usuario_bd, fecha),
  KEY ix_aud_fecha (fecha)
) ENGINE=InnoDB;
USE asistente_textil;
-- =====================================================================
-- 5.1 Núcleo de auditoría
-- =====================================================================
DELIMITER $$

-- Registra un evento y lo encadena con SHA-256 al evento anterior.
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

  SET v_origen = IF(SUBSTRING_INDEX(v_user,'@',1) = 'svc_appscript', 'APPS_SCRIPT', 'WORKBENCH');
  -- El correo del formulario solo se acepta si la sesión es la del servicio Apps Script
  SET v_app = IF(v_origen = 'APPS_SCRIPT', @app_usuario, NULL);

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

-- La bitácora es de SOLO INSERCIÓN: nadie (ni root) puede editarla o borrarla por DML.
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_auditoria_no_update
BEFORE UPDATE ON auditoria FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AUDITORIA: los registros de auditoría no se pueden modificar'$$

CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_auditoria_no_delete
BEFORE DELETE ON auditoria FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AUDITORIA: los registros de auditoría no se pueden eliminar'$$

-- Recalcula toda la cadena. Si alguien alteró la tabla por fuera (p. ej. root
-- eliminando triggers), devuelve el primer registro donde la cadena se rompe.
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_verificar_auditoria()
  SQL SECURITY DEFINER READS SQL DATA
BEGIN
  DECLARE fin INT DEFAULT 0;
  DECLARE v_id BIGINT; DECLARE v_prev_reg CHAR(64); DECLARE v_hash CHAR(64);
  DECLARE v_calc CHAR(64); DECLARE v_esperado CHAR(64) DEFAULT NULL;
  DECLARE v_total BIGINT DEFAULT 0; DECLARE v_error BIGINT DEFAULT NULL;
  DECLARE c CURSOR FOR
    SELECT id_auditoria, hash_anterior, hash_actual,
           SHA2(CONCAT_WS('|', IFNULL(hash_anterior,'GENESIS'), tabla, operacion, id_registro,
                IFNULL(CAST(datos_antes AS CHAR),''), IFNULL(CAST(datos_despues AS CHAR),''),
                usuario_bd, IFNULL(usuario_app,''), origen,
                DATE_FORMAT(fecha,'%Y-%m-%d %H:%i:%s.%f')), 256)
    FROM auditoria ORDER BY id_auditoria;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET fin = 1;
  OPEN c;
  ciclo: LOOP
    FETCH c INTO v_id, v_prev_reg, v_hash, v_calc;
    IF fin THEN LEAVE ciclo; END IF;
    SET v_total = v_total + 1;
    IF v_calc <> v_hash OR NOT (v_prev_reg <=> v_esperado) THEN
      SET v_error = v_id; LEAVE ciclo;
    END IF;
    SET v_esperado = v_hash;
  END LOOP;
  CLOSE c;
  SELECT v_total AS registros_revisados,
         IF(v_error IS NULL, 'INTEGRA', 'ALTERADA') AS estado_cadena,
         v_error AS primer_registro_alterado;
END$$
DELIMITER ;
USE asistente_textil;
-- =====================================================================
-- 6. TRIGGERS DE AUDITORÍA (generados: 3 por tabla de negocio)
--    Se ejecutan SIEMPRE, sea desde Workbench, Apps Script o consola.
-- =====================================================================
DELIMITER $$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_area_ins AFTER INSERT ON area FOR EACH ROW
  CALL sp_auditar('area', 'INSERT', NEW.id_area,
    NULL,
    JSON_OBJECT('id_area', NEW.id_area, 'nombre', NEW.nombre, 'orden_proceso', NEW.orden_proceso))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_area_upd AFTER UPDATE ON area FOR EACH ROW
  CALL sp_auditar('area', 'UPDATE', NEW.id_area,
    JSON_OBJECT('id_area', OLD.id_area, 'nombre', OLD.nombre, 'orden_proceso', OLD.orden_proceso),
    JSON_OBJECT('id_area', NEW.id_area, 'nombre', NEW.nombre, 'orden_proceso', NEW.orden_proceso))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_area_del AFTER DELETE ON area FOR EACH ROW
  CALL sp_auditar('area', 'DELETE', OLD.id_area,
    JSON_OBJECT('id_area', OLD.id_area, 'nombre', OLD.nombre, 'orden_proceso', OLD.orden_proceso),
    NULL)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_rol_responsable_ins AFTER INSERT ON rol_responsable FOR EACH ROW
  CALL sp_auditar('rol_responsable', 'INSERT', NEW.id_rol,
    NULL,
    JSON_OBJECT('id_rol', NEW.id_rol, 'nombre', NEW.nombre, 'id_area', NEW.id_area, 'es_jefe_area', NEW.es_jefe_area, 'contacto', NEW.contacto))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_rol_responsable_upd AFTER UPDATE ON rol_responsable FOR EACH ROW
  CALL sp_auditar('rol_responsable', 'UPDATE', NEW.id_rol,
    JSON_OBJECT('id_rol', OLD.id_rol, 'nombre', OLD.nombre, 'id_area', OLD.id_area, 'es_jefe_area', OLD.es_jefe_area, 'contacto', OLD.contacto),
    JSON_OBJECT('id_rol', NEW.id_rol, 'nombre', NEW.nombre, 'id_area', NEW.id_area, 'es_jefe_area', NEW.es_jefe_area, 'contacto', NEW.contacto))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_rol_responsable_del AFTER DELETE ON rol_responsable FOR EACH ROW
  CALL sp_auditar('rol_responsable', 'DELETE', OLD.id_rol,
    JSON_OBJECT('id_rol', OLD.id_rol, 'nombre', OLD.nombre, 'id_area', OLD.id_area, 'es_jefe_area', OLD.es_jefe_area, 'contacto', OLD.contacto),
    NULL)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_usuario_app_ins AFTER INSERT ON usuario_app FOR EACH ROW
  CALL sp_auditar('usuario_app', 'INSERT', NEW.id_usuario,
    NULL,
    JSON_OBJECT('id_usuario', NEW.id_usuario, 'codigo_fotocheck', NEW.codigo_fotocheck, 'email', NEW.email, 'nombre', NEW.nombre, 'perfil', NEW.perfil, 'id_area', NEW.id_area, 'activo', NEW.activo))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_usuario_app_upd AFTER UPDATE ON usuario_app FOR EACH ROW
  CALL sp_auditar('usuario_app', 'UPDATE', NEW.id_usuario,
    JSON_OBJECT('id_usuario', OLD.id_usuario, 'codigo_fotocheck', OLD.codigo_fotocheck, 'email', OLD.email, 'nombre', OLD.nombre, 'perfil', OLD.perfil, 'id_area', OLD.id_area, 'activo', OLD.activo),
    JSON_OBJECT('id_usuario', NEW.id_usuario, 'codigo_fotocheck', NEW.codigo_fotocheck, 'email', NEW.email, 'nombre', NEW.nombre, 'perfil', NEW.perfil, 'id_area', NEW.id_area, 'activo', NEW.activo))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_usuario_app_del AFTER DELETE ON usuario_app FOR EACH ROW
  CALL sp_auditar('usuario_app', 'DELETE', OLD.id_usuario,
    JSON_OBJECT('id_usuario', OLD.id_usuario, 'codigo_fotocheck', OLD.codigo_fotocheck, 'email', OLD.email, 'nombre', OLD.nombre, 'perfil', OLD.perfil, 'id_area', OLD.id_area, 'activo', OLD.activo),
    NULL)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_acceso_app_ins AFTER INSERT ON acceso_app FOR EACH ROW
  CALL sp_auditar('acceso_app', 'INSERT', NEW.id_acceso,
    NULL,
    JSON_OBJECT('id_acceso', NEW.id_acceso, 'id_usuario', NEW.id_usuario, 'codigo_leido', NEW.codigo_leido, 'metodo', NEW.metodo, 'resultado', NEW.resultado, 'fecha', NEW.fecha))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_acceso_app_upd AFTER UPDATE ON acceso_app FOR EACH ROW
  CALL sp_auditar('acceso_app', 'UPDATE', NEW.id_acceso,
    JSON_OBJECT('id_acceso', OLD.id_acceso, 'id_usuario', OLD.id_usuario, 'codigo_leido', OLD.codigo_leido, 'metodo', OLD.metodo, 'resultado', OLD.resultado, 'fecha', OLD.fecha),
    JSON_OBJECT('id_acceso', NEW.id_acceso, 'id_usuario', NEW.id_usuario, 'codigo_leido', NEW.codigo_leido, 'metodo', NEW.metodo, 'resultado', NEW.resultado, 'fecha', NEW.fecha))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_acceso_app_del AFTER DELETE ON acceso_app FOR EACH ROW
  CALL sp_auditar('acceso_app', 'DELETE', OLD.id_acceso,
    JSON_OBJECT('id_acceso', OLD.id_acceso, 'id_usuario', OLD.id_usuario, 'codigo_leido', OLD.codigo_leido, 'metodo', OLD.metodo, 'resultado', OLD.resultado, 'fecha', OLD.fecha),
    NULL)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_fuente_documento_ins AFTER INSERT ON fuente_documento FOR EACH ROW
  CALL sp_auditar('fuente_documento', 'INSERT', NEW.id_fuente,
    NULL,
    JSON_OBJECT('id_fuente', NEW.id_fuente, 'titulo', NEW.titulo, 'tipo', NEW.tipo, 'version', NEW.version, 'fecha_publicacion', NEW.fecha_publicacion, 'ubicacion', NEW.ubicacion))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_fuente_documento_upd AFTER UPDATE ON fuente_documento FOR EACH ROW
  CALL sp_auditar('fuente_documento', 'UPDATE', NEW.id_fuente,
    JSON_OBJECT('id_fuente', OLD.id_fuente, 'titulo', OLD.titulo, 'tipo', OLD.tipo, 'version', OLD.version, 'fecha_publicacion', OLD.fecha_publicacion, 'ubicacion', OLD.ubicacion),
    JSON_OBJECT('id_fuente', NEW.id_fuente, 'titulo', NEW.titulo, 'tipo', NEW.tipo, 'version', NEW.version, 'fecha_publicacion', NEW.fecha_publicacion, 'ubicacion', NEW.ubicacion))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_fuente_documento_del AFTER DELETE ON fuente_documento FOR EACH ROW
  CALL sp_auditar('fuente_documento', 'DELETE', OLD.id_fuente,
    JSON_OBJECT('id_fuente', OLD.id_fuente, 'titulo', OLD.titulo, 'tipo', OLD.tipo, 'version', OLD.version, 'fecha_publicacion', OLD.fecha_publicacion, 'ubicacion', OLD.ubicacion),
    NULL)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_procedimiento_ins AFTER INSERT ON procedimiento FOR EACH ROW
  CALL sp_auditar('procedimiento', 'INSERT', NEW.id_procedimiento,
    NULL,
    JSON_OBJECT('id_procedimiento', NEW.id_procedimiento, 'codigo', NEW.codigo, 'titulo', NEW.titulo, 'id_area', NEW.id_area, 'contenido', NEW.contenido, 'palabras_clave', NEW.palabras_clave, 'id_fuente', NEW.id_fuente, 'version', NEW.version, 'fecha_vigencia', NEW.fecha_vigencia, 'estado', NEW.estado))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_procedimiento_upd AFTER UPDATE ON procedimiento FOR EACH ROW
  CALL sp_auditar('procedimiento', 'UPDATE', NEW.id_procedimiento,
    JSON_OBJECT('id_procedimiento', OLD.id_procedimiento, 'codigo', OLD.codigo, 'titulo', OLD.titulo, 'id_area', OLD.id_area, 'contenido', OLD.contenido, 'palabras_clave', OLD.palabras_clave, 'id_fuente', OLD.id_fuente, 'version', OLD.version, 'fecha_vigencia', OLD.fecha_vigencia, 'estado', OLD.estado),
    JSON_OBJECT('id_procedimiento', NEW.id_procedimiento, 'codigo', NEW.codigo, 'titulo', NEW.titulo, 'id_area', NEW.id_area, 'contenido', NEW.contenido, 'palabras_clave', NEW.palabras_clave, 'id_fuente', NEW.id_fuente, 'version', NEW.version, 'fecha_vigencia', NEW.fecha_vigencia, 'estado', NEW.estado))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_procedimiento_del AFTER DELETE ON procedimiento FOR EACH ROW
  CALL sp_auditar('procedimiento', 'DELETE', OLD.id_procedimiento,
    JSON_OBJECT('id_procedimiento', OLD.id_procedimiento, 'codigo', OLD.codigo, 'titulo', OLD.titulo, 'id_area', OLD.id_area, 'contenido', OLD.contenido, 'palabras_clave', OLD.palabras_clave, 'id_fuente', OLD.id_fuente, 'version', OLD.version, 'fecha_vigencia', OLD.fecha_vigencia, 'estado', OLD.estado),
    NULL)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_pedido_ins AFTER INSERT ON pedido FOR EACH ROW
  CALL sp_auditar('pedido', 'INSERT', NEW.id_pedido,
    NULL,
    JSON_OBJECT('id_pedido', NEW.id_pedido, 'codigo', NEW.codigo, 'cliente', NEW.cliente, 'prenda', NEW.prenda, 'cantidad', NEW.cantidad, 'fecha_entrega', NEW.fecha_entrega, 'id_area_actual', NEW.id_area_actual, 'avance_pct', NEW.avance_pct, 'estado', NEW.estado, 'id_fuente', NEW.id_fuente))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_pedido_upd AFTER UPDATE ON pedido FOR EACH ROW
  CALL sp_auditar('pedido', 'UPDATE', NEW.id_pedido,
    JSON_OBJECT('id_pedido', OLD.id_pedido, 'codigo', OLD.codigo, 'cliente', OLD.cliente, 'prenda', OLD.prenda, 'cantidad', OLD.cantidad, 'fecha_entrega', OLD.fecha_entrega, 'id_area_actual', OLD.id_area_actual, 'avance_pct', OLD.avance_pct, 'estado', OLD.estado, 'id_fuente', OLD.id_fuente),
    JSON_OBJECT('id_pedido', NEW.id_pedido, 'codigo', NEW.codigo, 'cliente', NEW.cliente, 'prenda', NEW.prenda, 'cantidad', NEW.cantidad, 'fecha_entrega', NEW.fecha_entrega, 'id_area_actual', NEW.id_area_actual, 'avance_pct', NEW.avance_pct, 'estado', NEW.estado, 'id_fuente', NEW.id_fuente))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_pedido_del AFTER DELETE ON pedido FOR EACH ROW
  CALL sp_auditar('pedido', 'DELETE', OLD.id_pedido,
    JSON_OBJECT('id_pedido', OLD.id_pedido, 'codigo', OLD.codigo, 'cliente', OLD.cliente, 'prenda', OLD.prenda, 'cantidad', OLD.cantidad, 'fecha_entrega', OLD.fecha_entrega, 'id_area_actual', OLD.id_area_actual, 'avance_pct', OLD.avance_pct, 'estado', OLD.estado, 'id_fuente', OLD.id_fuente),
    NULL)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_pedido_avance_ins AFTER INSERT ON pedido_avance FOR EACH ROW
  CALL sp_auditar('pedido_avance', 'INSERT', NEW.id_avance,
    NULL,
    JSON_OBJECT('id_avance', NEW.id_avance, 'id_pedido', NEW.id_pedido, 'id_area', NEW.id_area, 'avance_pct', NEW.avance_pct, 'observacion', NEW.observacion, 'registrado_en', NEW.registrado_en))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_pedido_avance_upd AFTER UPDATE ON pedido_avance FOR EACH ROW
  CALL sp_auditar('pedido_avance', 'UPDATE', NEW.id_avance,
    JSON_OBJECT('id_avance', OLD.id_avance, 'id_pedido', OLD.id_pedido, 'id_area', OLD.id_area, 'avance_pct', OLD.avance_pct, 'observacion', OLD.observacion, 'registrado_en', OLD.registrado_en),
    JSON_OBJECT('id_avance', NEW.id_avance, 'id_pedido', NEW.id_pedido, 'id_area', NEW.id_area, 'avance_pct', NEW.avance_pct, 'observacion', NEW.observacion, 'registrado_en', NEW.registrado_en))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_pedido_avance_del AFTER DELETE ON pedido_avance FOR EACH ROW
  CALL sp_auditar('pedido_avance', 'DELETE', OLD.id_avance,
    JSON_OBJECT('id_avance', OLD.id_avance, 'id_pedido', OLD.id_pedido, 'id_area', OLD.id_area, 'avance_pct', OLD.avance_pct, 'observacion', OLD.observacion, 'registrado_en', OLD.registrado_en),
    NULL)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_tipo_incidencia_ins AFTER INSERT ON tipo_incidencia FOR EACH ROW
  CALL sp_auditar('tipo_incidencia', 'INSERT', NEW.id_tipo,
    NULL,
    JSON_OBJECT('id_tipo', NEW.id_tipo, 'nombre', NEW.nombre, 'descripcion', NEW.descripcion, 'criticidad', NEW.criticidad, 'id_rol', NEW.id_rol))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_tipo_incidencia_upd AFTER UPDATE ON tipo_incidencia FOR EACH ROW
  CALL sp_auditar('tipo_incidencia', 'UPDATE', NEW.id_tipo,
    JSON_OBJECT('id_tipo', OLD.id_tipo, 'nombre', OLD.nombre, 'descripcion', OLD.descripcion, 'criticidad', OLD.criticidad, 'id_rol', OLD.id_rol),
    JSON_OBJECT('id_tipo', NEW.id_tipo, 'nombre', NEW.nombre, 'descripcion', NEW.descripcion, 'criticidad', NEW.criticidad, 'id_rol', NEW.id_rol))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_tipo_incidencia_del AFTER DELETE ON tipo_incidencia FOR EACH ROW
  CALL sp_auditar('tipo_incidencia', 'DELETE', OLD.id_tipo,
    JSON_OBJECT('id_tipo', OLD.id_tipo, 'nombre', OLD.nombre, 'descripcion', OLD.descripcion, 'criticidad', OLD.criticidad, 'id_rol', OLD.id_rol),
    NULL)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_incidencia_ins AFTER INSERT ON incidencia FOR EACH ROW
  CALL sp_auditar('incidencia', 'INSERT', NEW.id_incidencia,
    NULL,
    JSON_OBJECT('id_incidencia', NEW.id_incidencia, 'id_usuario', NEW.id_usuario, 'id_tipo', NEW.id_tipo, 'id_pedido', NEW.id_pedido, 'descripcion', NEW.descripcion, 'estado', NEW.estado, 'registrada_en', NEW.registrada_en))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_incidencia_upd AFTER UPDATE ON incidencia FOR EACH ROW
  CALL sp_auditar('incidencia', 'UPDATE', NEW.id_incidencia,
    JSON_OBJECT('id_incidencia', OLD.id_incidencia, 'id_usuario', OLD.id_usuario, 'id_tipo', OLD.id_tipo, 'id_pedido', OLD.id_pedido, 'descripcion', OLD.descripcion, 'estado', OLD.estado, 'registrada_en', OLD.registrada_en),
    JSON_OBJECT('id_incidencia', NEW.id_incidencia, 'id_usuario', NEW.id_usuario, 'id_tipo', NEW.id_tipo, 'id_pedido', NEW.id_pedido, 'descripcion', NEW.descripcion, 'estado', NEW.estado, 'registrada_en', NEW.registrada_en))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_incidencia_del AFTER DELETE ON incidencia FOR EACH ROW
  CALL sp_auditar('incidencia', 'DELETE', OLD.id_incidencia,
    JSON_OBJECT('id_incidencia', OLD.id_incidencia, 'id_usuario', OLD.id_usuario, 'id_tipo', OLD.id_tipo, 'id_pedido', OLD.id_pedido, 'descripcion', OLD.descripcion, 'estado', OLD.estado, 'registrada_en', OLD.registrada_en),
    NULL)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_consulta_ins AFTER INSERT ON consulta FOR EACH ROW
  CALL sp_auditar('consulta', 'INSERT', NEW.id_consulta,
    NULL,
    JSON_OBJECT('id_consulta', NEW.id_consulta, 'id_usuario', NEW.id_usuario, 'tipo', NEW.tipo, 'texto', NEW.texto, 'respondida', NEW.respondida, 'id_procedimiento', NEW.id_procedimiento, 'id_pedido', NEW.id_pedido, 'id_rol_derivado', NEW.id_rol_derivado, 'realizada_en', NEW.realizada_en))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_consulta_upd AFTER UPDATE ON consulta FOR EACH ROW
  CALL sp_auditar('consulta', 'UPDATE', NEW.id_consulta,
    JSON_OBJECT('id_consulta', OLD.id_consulta, 'id_usuario', OLD.id_usuario, 'tipo', OLD.tipo, 'texto', OLD.texto, 'respondida', OLD.respondida, 'id_procedimiento', OLD.id_procedimiento, 'id_pedido', OLD.id_pedido, 'id_rol_derivado', OLD.id_rol_derivado, 'realizada_en', OLD.realizada_en),
    JSON_OBJECT('id_consulta', NEW.id_consulta, 'id_usuario', NEW.id_usuario, 'tipo', NEW.tipo, 'texto', NEW.texto, 'respondida', NEW.respondida, 'id_procedimiento', NEW.id_procedimiento, 'id_pedido', NEW.id_pedido, 'id_rol_derivado', NEW.id_rol_derivado, 'realizada_en', NEW.realizada_en))$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_consulta_del AFTER DELETE ON consulta FOR EACH ROW
  CALL sp_auditar('consulta', 'DELETE', OLD.id_consulta,
    JSON_OBJECT('id_consulta', OLD.id_consulta, 'id_usuario', OLD.id_usuario, 'tipo', OLD.tipo, 'texto', OLD.texto, 'respondida', OLD.respondida, 'id_procedimiento', OLD.id_procedimiento, 'id_pedido', OLD.id_pedido, 'id_rol_derivado', OLD.id_rol_derivado, 'realizada_en', OLD.realizada_en),
    NULL)$$
DELIMITER ;
USE asistente_textil;
-- =====================================================================
-- 7. API PARA GOOGLE APPS SCRIPT
--    La cuenta svc_appscript SOLO puede ejecutar estos procedimientos.
--    No ve tablas: no puede leer ni modificar nada fuera de esta API.
--    Cada procedimiento identifica al usuario por su fotocheck (p_email acepta
--    el código TDV-NNNNNN o el correo) y la auditoría guarda "código · nombre"
--    junto a la cuenta real de la sesión.
-- =====================================================================
DELIMITER $$

-- Identifica al usuario por su código de fotocheck (o por su correo, si lo tiene)
-- y fija @app_usuario = "TDV-000123 · Nombre" para la auditoría (RN01).
CREATE DEFINER='owner_textil'@'localhost' FUNCTION fn_id_usuario_app(p_id VARCHAR(120))
RETURNS INT UNSIGNED READS SQL DATA SQL SECURITY DEFINER
BEGIN
  DECLARE v_id INT UNSIGNED DEFAULT NULL; DECLARE v_etq VARCHAR(120);
  SELECT id_usuario, LEFT(CONCAT(codigo_fotocheck, ' · ', nombre), 120) INTO v_id, v_etq
    FROM usuario_app
   WHERE (codigo_fotocheck = UPPER(TRIM(p_id)) OR email = LOWER(TRIM(p_id))) AND activo = TRUE
   LIMIT 1;
  IF v_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Usuario no autorizado o inactivo';
  END IF;
  SET @app_usuario = v_etq;
  RETURN v_id;
END$$

-- RF01 + RF04 + RF05 : pregunta en lenguaje natural -> procedimiento con fuente y versión
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_app_buscar_procedimiento(
  IN p_email VARCHAR(120), IN p_pregunta VARCHAR(500))
  SQL SECURITY DEFINER
BEGIN
  DECLARE v_usr INT UNSIGNED; DECLARE v_area TINYINT UNSIGNED;
  DECLARE v_proc INT UNSIGNED DEFAULT NULL; DECLARE v_rol SMALLINT UNSIGNED;
  SET v_usr = fn_id_usuario_app(p_email);
  SELECT id_area INTO v_area FROM usuario_app WHERE id_usuario = v_usr;

  SELECT id_procedimiento INTO v_proc FROM procedimiento
   WHERE estado = 'VIGENTE'
     AND MATCH(titulo, contenido, palabras_clave) AGAINST (p_pregunta IN NATURAL LANGUAGE MODE) > 0
   ORDER BY MATCH(titulo, contenido, palabras_clave) AGAINST (p_pregunta IN NATURAL LANGUAGE MODE) DESC
   LIMIT 1;

  IF v_proc IS NOT NULL THEN
    INSERT INTO consulta (id_usuario, tipo, texto, respondida, id_procedimiento)
    VALUES (v_usr, 'PROCEDIMIENTO', p_pregunta, TRUE, v_proc);
    SELECT 'RESPONDIDA' AS resultado, p.codigo, p.titulo, a.nombre AS area, p.contenido,
           f.titulo AS fuente, f.version AS version_fuente, f.fecha_publicacion,
           p.version AS version_procedimiento, p.fecha_vigencia,
           NULL AS responsable, NULL AS contacto
      FROM procedimiento p JOIN area a USING (id_area) JOIN fuente_documento f USING (id_fuente)
     WHERE p.id_procedimiento = v_proc;
  ELSE
    -- RN02: sin sustento no se inventa respuesta; se deriva al jefe del área del usuario
    SELECT id_rol INTO v_rol FROM rol_responsable WHERE id_area = v_area AND es_jefe_area LIMIT 1;
    INSERT INTO consulta (id_usuario, tipo, texto, respondida, id_rol_derivado)
    VALUES (v_usr, 'PROCEDIMIENTO', p_pregunta, FALSE, v_rol);
    SELECT 'SIN_INFORMACION' AS resultado, NULL AS codigo,
           'No hay un procedimiento registrado que responda su consulta.' AS titulo,
           NULL AS area, NULL AS contenido, NULL AS fuente, NULL AS version_fuente,
           NULL AS fecha_publicacion, NULL AS version_procedimiento, NULL AS fecha_vigencia,
           r.nombre AS responsable, r.contacto
      FROM rol_responsable r WHERE r.id_rol = v_rol;
  END IF;
END$$

-- RF02 + RF04 + RNF02 : estado y avance de un pedido por código
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_app_consultar_pedido(
  IN p_email VARCHAR(120), IN p_codigo VARCHAR(20))
  SQL SECURITY DEFINER
BEGIN
  DECLARE v_usr INT UNSIGNED; DECLARE v_perfil VARCHAR(12);
  DECLARE v_ped INT UNSIGNED DEFAULT NULL; DECLARE v_rol SMALLINT UNSIGNED;
  SET v_usr = fn_id_usuario_app(p_email);
  SELECT perfil INTO v_perfil FROM usuario_app WHERE id_usuario = v_usr;
  SELECT id_pedido INTO v_ped FROM pedido WHERE codigo = UPPER(TRIM(p_codigo));

  IF v_ped IS NOT NULL THEN
    INSERT INTO consulta (id_usuario, tipo, texto, respondida, id_pedido)
    VALUES (v_usr, 'PEDIDO', p_codigo, TRUE, v_ped);
    SELECT 'RESPONDIDA' AS resultado, p.codigo,
           IF(v_perfil = 'SUPERVISOR', p.cliente, 'Reservado') AS cliente,   -- RNF02
           p.prenda, p.cantidad, p.fecha_entrega, a.nombre AS area_actual,
           p.avance_pct, p.estado,
           (SELECT observacion FROM pedido_avance pa WHERE pa.id_pedido = p.id_pedido
             ORDER BY registrado_en DESC, id_avance DESC LIMIT 1) AS ultima_observacion,
           f.titulo AS fuente, p.actualizado_en AS fecha_dato,
           NULL AS responsable, NULL AS contacto
      FROM pedido p JOIN area a ON a.id_area = p.id_area_actual
      JOIN fuente_documento f ON f.id_fuente = p.id_fuente
     WHERE p.id_pedido = v_ped;
  ELSE
    SELECT id_rol INTO v_rol FROM rol_responsable WHERE nombre = 'Analista de Planeamiento';
    INSERT INTO consulta (id_usuario, tipo, texto, respondida, id_rol_derivado)
    VALUES (v_usr, 'PEDIDO', p_codigo, FALSE, v_rol);
    SELECT 'SIN_INFORMACION' AS resultado, p_codigo AS codigo, NULL AS cliente, NULL AS prenda,
           NULL AS cantidad, NULL AS fecha_entrega, NULL AS area_actual, NULL AS avance_pct,
           NULL AS estado, 'El código no existe en el sistema.' AS ultima_observacion,
           NULL AS fuente, NULL AS fecha_dato, r.nombre AS responsable, r.contacto
      FROM rol_responsable r WHERE r.id_rol = v_rol;
  END IF;
END$$

-- Lista para el desplegable del formulario
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_app_listar_tipos_incidencia()
  SQL SECURITY DEFINER READS SQL DATA
BEGIN
  SELECT id_tipo, nombre, criticidad FROM tipo_incidencia ORDER BY nombre;
END$$

-- RF03 + RN03 : registra la incidencia y devuelve el responsable según la matriz.
-- El sistema NO ejecuta acciones: solo deriva; la decisión es humana.
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_app_registrar_incidencia(
  IN p_email VARCHAR(120), IN p_id_tipo SMALLINT UNSIGNED,
  IN p_codigo_pedido VARCHAR(20), IN p_descripcion VARCHAR(500))
  SQL SECURITY DEFINER
BEGIN
  DECLARE v_usr INT UNSIGNED; DECLARE v_ped INT UNSIGNED DEFAULT NULL;
  DECLARE v_rol SMALLINT UNSIGNED DEFAULT NULL; DECLARE v_inc INT UNSIGNED;
  SET v_usr = fn_id_usuario_app(p_email);

  IF p_descripcion IS NULL OR CHAR_LENGTH(TRIM(p_descripcion)) < 10 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Describa la incidencia (mínimo 10 caracteres)';
  END IF;
  SELECT id_rol INTO v_rol FROM tipo_incidencia WHERE id_tipo = p_id_tipo;
  IF v_rol IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tipo de incidencia no válido';
  END IF;
  IF p_codigo_pedido IS NOT NULL AND TRIM(p_codigo_pedido) <> '' THEN
    SELECT id_pedido INTO v_ped FROM pedido WHERE codigo = UPPER(TRIM(p_codigo_pedido));
    IF v_ped IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El código de pedido no existe';
    END IF;
  END IF;

  INSERT INTO incidencia (id_usuario, id_tipo, id_pedido, descripcion)
  VALUES (v_usr, p_id_tipo, v_ped, TRIM(p_descripcion));
  SET v_inc = LAST_INSERT_ID();
  INSERT INTO consulta (id_usuario, tipo, texto, respondida, id_pedido, id_rol_derivado)
  VALUES (v_usr, 'INCIDENCIA', LEFT(p_descripcion, 500), TRUE, v_ped, v_rol);

  SELECT v_inc AS id_incidencia, t.nombre AS tipo, t.criticidad,
         r.nombre AS responsable, r.contacto,
         IF(t.criticidad IN ('ALTA','CRITICA'),
            'Detenga la acción y espere indicación del responsable. El sistema no ejecuta acciones críticas.',
            'Incidencia derivada al responsable.') AS indicacion
    FROM tipo_incidencia t JOIN rol_responsable r USING (id_rol)
   WHERE t.id_tipo = p_id_tipo;
END$$
-- ---------------------------------------------------------------------
-- 7.1 API v2 (TDV Connect): identificación por fotocheck y módulos del operario
-- ---------------------------------------------------------------------

-- Ingreso por código de barras del fotocheck. Registra el intento (aceptado o
-- rechazado) en acceso_app y devuelve el perfil del usuario.
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_app_identificar(
  IN p_codigo VARCHAR(40), IN p_metodo VARCHAR(10))
  SQL SECURITY DEFINER
BEGIN
  DECLARE v_usr INT UNSIGNED DEFAULT NULL; DECLARE v_cod VARCHAR(40);
  SET v_cod = UPPER(TRIM(p_codigo));
  IF p_metodo NOT IN ('CAMARA','LECTOR','MANUAL') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Método de lectura no válido';
  END IF;
  SELECT id_usuario INTO v_usr FROM usuario_app
   WHERE codigo_fotocheck = v_cod AND activo = TRUE;
  IF v_usr IS NULL THEN
    SET @app_usuario = LEFT(CONCAT('NO REGISTRADO · ', v_cod), 120);
    INSERT INTO acceso_app (id_usuario, codigo_leido, metodo, resultado)
    VALUES (NULL, LEFT(v_cod, 40), p_metodo, 'RECHAZADO');
    SELECT 'RECHAZADO' AS resultado, v_cod AS codigo_fotocheck, NULL AS nombre,
           NULL AS perfil, NULL AS area, NULL AS id_area;
  ELSE
    SET v_usr = fn_id_usuario_app(v_cod);
    INSERT INTO acceso_app (id_usuario, codigo_leido, metodo, resultado)
    VALUES (v_usr, v_cod, p_metodo, 'ACEPTADO');
    SELECT 'ACEPTADO' AS resultado, u.codigo_fotocheck, u.nombre, u.perfil,
           a.nombre AS area, u.id_area
      FROM usuario_app u JOIN area a USING (id_area) WHERE u.id_usuario = v_usr;
  END IF;
END$$

-- Inicio: indicadores del área y del usuario
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_app_resumen(IN p_usuario VARCHAR(120))
  SQL SECURITY DEFINER READS SQL DATA
BEGIN
  DECLARE v_usr INT UNSIGNED; DECLARE v_area TINYINT UNSIGNED;
  SET v_usr = fn_id_usuario_app(p_usuario);
  SELECT id_area INTO v_area FROM usuario_app WHERE id_usuario = v_usr;
  SELECT u.nombre, u.perfil, a.nombre AS area, u.codigo_fotocheck,
    (SELECT COUNT(*) FROM pedido WHERE id_area_actual = v_area AND estado IN ('PROGRAMADO','EN_PROCESO','DETENIDO')) AS ordenes_area,
    (SELECT COUNT(*) FROM pedido WHERE id_area_actual = v_area AND estado = 'DETENIDO') AS ordenes_detenidas,
    (SELECT IFNULL(ROUND(AVG(avance_pct)),0) FROM pedido WHERE id_area_actual = v_area AND estado <> 'DESPACHADO') AS avance_promedio,
    (SELECT COUNT(*) FROM incidencia WHERE id_usuario = v_usr AND estado <> 'CERRADA') AS incidencias_abiertas,
    (SELECT COUNT(*) FROM procedimiento WHERE id_area = v_area AND estado = 'VIGENTE') AS procedimientos_area,
    (SELECT COUNT(*) FROM consulta WHERE id_usuario = v_usr AND DATE(realizada_en) = CURDATE()) AS consultas_hoy
  FROM usuario_app u JOIN area a USING (id_area) WHERE u.id_usuario = v_usr;
END$$

-- Mis órdenes: pedidos que están hoy en el área del usuario (RNF02: cliente según perfil)
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_app_mis_ordenes(IN p_usuario VARCHAR(120))
  SQL SECURITY DEFINER READS SQL DATA
BEGIN
  DECLARE v_usr INT UNSIGNED; DECLARE v_area TINYINT UNSIGNED; DECLARE v_perfil VARCHAR(12);
  SET v_usr = fn_id_usuario_app(p_usuario);
  SELECT id_area, perfil INTO v_area, v_perfil FROM usuario_app WHERE id_usuario = v_usr;
  SELECT p.codigo, IF(v_perfil = 'SUPERVISOR', p.cliente, 'Reservado') AS cliente,
         p.prenda, p.cantidad, p.fecha_entrega, p.avance_pct, p.estado,
         DATEDIFF(p.fecha_entrega, CURDATE()) AS dias_para_entrega,
         f.titulo AS fuente, p.actualizado_en AS fecha_dato
    FROM pedido p JOIN fuente_documento f ON f.id_fuente = p.id_fuente
   WHERE p.id_area_actual = v_area AND p.estado <> 'DESPACHADO'
   ORDER BY FIELD(p.estado,'DETENIDO','EN_PROCESO','PROGRAMADO','TERMINADO'), p.fecha_entrega;
END$$

-- Procedimientos vigentes (catálogo navegable, RF04: fuente y versión)
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_app_listar_procedimientos(IN p_usuario VARCHAR(120))
  SQL SECURITY DEFINER READS SQL DATA
BEGIN
  DECLARE v_usr INT UNSIGNED; DECLARE v_area TINYINT UNSIGNED;
  SET v_usr = fn_id_usuario_app(p_usuario);
  SELECT id_area INTO v_area FROM usuario_app WHERE id_usuario = v_usr;
  SELECT p.codigo, p.titulo, a.nombre AS area, (p.id_area = v_area) AS es_mi_area,
         p.contenido, f.titulo AS fuente, f.tipo AS tipo_fuente, f.version AS version_fuente,
         f.fecha_publicacion, p.version AS version_procedimiento, p.fecha_vigencia
    FROM procedimiento p JOIN area a USING (id_area) JOIN fuente_documento f USING (id_fuente)
   WHERE p.estado = 'VIGENTE'
   ORDER BY (p.id_area = v_area) DESC, a.orden_proceso, p.codigo;
END$$

-- Seguimiento: historial de avance por área de un pedido (RF02)
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_app_historial_pedido(
  IN p_usuario VARCHAR(120), IN p_codigo VARCHAR(20))
  SQL SECURITY DEFINER READS SQL DATA
BEGIN
  DECLARE v_usr INT UNSIGNED;
  SET v_usr = fn_id_usuario_app(p_usuario);
  SELECT a.nombre AS area, a.orden_proceso, pa.avance_pct, pa.observacion, pa.registrado_en
    FROM pedido_avance pa JOIN pedido p ON p.id_pedido = pa.id_pedido
    JOIN area a ON a.id_area = pa.id_area
   WHERE p.codigo = UPPER(TRIM(p_codigo))
   ORDER BY pa.registrado_en, pa.id_avance;
END$$

-- Incidencias que reportó el usuario y su estado (RN03: la atiende una persona)
CREATE DEFINER='owner_textil'@'localhost' PROCEDURE sp_app_mis_incidencias(IN p_usuario VARCHAR(120))
  SQL SECURITY DEFINER READS SQL DATA
BEGIN
  DECLARE v_usr INT UNSIGNED;
  SET v_usr = fn_id_usuario_app(p_usuario);
  SELECT i.id_incidencia, i.registrada_en, t.nombre AS tipo, t.criticidad,
         p.codigo AS codigo_pedido, i.descripcion, i.estado,
         r.nombre AS responsable, r.contacto
    FROM incidencia i JOIN tipo_incidencia t USING (id_tipo)
    JOIN rol_responsable r ON r.id_rol = t.id_rol
    LEFT JOIN pedido p ON p.id_pedido = i.id_pedido
   WHERE i.id_usuario = v_usr
   ORDER BY i.registrada_en DESC, i.id_incidencia DESC LIMIT 20;
END$$

DELIMITER ;

-- =====================================================================
-- 8. VISTAS DE CONSULTA PARA WORKBENCH
-- =====================================================================
CREATE DEFINER='owner_textil'@'localhost' SQL SECURITY DEFINER VIEW v_auditoria AS
SELECT id_auditoria, fecha, origen, usuario_bd,
       IFNULL(usuario_app, '-') AS usuario_formulario,
       operacion, tabla, id_registro, datos_antes, datos_despues, id_conexion
  FROM auditoria;

CREATE DEFINER='owner_textil'@'localhost' SQL SECURITY DEFINER VIEW v_consultas_sin_respuesta AS
SELECT c.id_consulta, c.realizada_en, c.tipo, c.texto, a.nombre AS area_usuario,
       u.perfil, r.nombre AS derivado_a
  FROM consulta c JOIN usuario_app u USING (id_usuario)
  JOIN area a ON a.id_area = u.id_area
  LEFT JOIN rol_responsable r ON r.id_rol = c.id_rol_derivado
 WHERE c.respondida = FALSE;

CREATE DEFINER='owner_textil'@'localhost' SQL SECURITY DEFINER VIEW v_pedido_estado AS
SELECT p.codigo, p.cliente, p.prenda, p.cantidad, p.fecha_entrega, a.nombre AS area_actual,
       p.avance_pct, p.estado, f.titulo AS fuente, p.actualizado_en,
       DATEDIFF(p.fecha_entrega, CURDATE()) AS dias_para_entrega
  FROM pedido p JOIN area a ON a.id_area = p.id_area_actual
  JOIN fuente_documento f ON f.id_fuente = p.id_fuente;
USE asistente_textil;
-- =====================================================================
-- 9. ROLES, CUENTAS PERSONALES Y PRIVILEGIOS (mínimo privilegio)
--    Regla de oro: UNA cuenta MySQL por persona. Nunca compartir cuentas.
--    Ningún rol recibe: DROP, ALTER, TRIGGER, CREATE ROUTINE, SUPER,
--    GRANT OPTION, ni INSERT/UPDATE/DELETE sobre la tabla auditoria.
--    => nadie puede apagar los triggers ni borrar su rastro.
-- =====================================================================
DROP ROLE IF EXISTS 'rol_administrador', 'rol_planeamiento', 'rol_appscript';
CREATE ROLE 'rol_administrador';
CREATE ROLE 'rol_planeamiento';
CREATE ROLE 'rol_appscript';

-- ---------- ADMINISTRADOR: gestiona datos maestros y operación --------
GRANT SELECT ON asistente_textil.* TO 'rol_administrador';   -- incluye auditoría (solo lectura)
GRANT INSERT, UPDATE, DELETE ON asistente_textil.area             TO 'rol_administrador';
GRANT INSERT, UPDATE, DELETE ON asistente_textil.rol_responsable  TO 'rol_administrador';
GRANT INSERT, UPDATE, DELETE ON asistente_textil.usuario_app      TO 'rol_administrador';
GRANT INSERT, UPDATE, DELETE ON asistente_textil.fuente_documento TO 'rol_administrador';
GRANT INSERT, UPDATE, DELETE ON asistente_textil.procedimiento    TO 'rol_administrador';
GRANT INSERT, UPDATE, DELETE ON asistente_textil.pedido           TO 'rol_administrador';
GRANT INSERT, UPDATE, DELETE ON asistente_textil.pedido_avance    TO 'rol_administrador';
GRANT INSERT, UPDATE, DELETE ON asistente_textil.tipo_incidencia  TO 'rol_administrador';
GRANT INSERT, UPDATE, DELETE ON asistente_textil.incidencia       TO 'rol_administrador';
GRANT INSERT, UPDATE, DELETE ON asistente_textil.consulta         TO 'rol_administrador';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_verificar_auditoria TO 'rol_administrador';

-- ---------- PLANEAMIENTO: pedidos y avance; sin borrar nada ----------
GRANT SELECT ON asistente_textil.area             TO 'rol_planeamiento';
GRANT SELECT ON asistente_textil.rol_responsable  TO 'rol_planeamiento';
GRANT SELECT ON asistente_textil.fuente_documento TO 'rol_planeamiento';
GRANT SELECT ON asistente_textil.procedimiento    TO 'rol_planeamiento';
GRANT SELECT ON asistente_textil.tipo_incidencia  TO 'rol_planeamiento';
GRANT SELECT, INSERT, UPDATE ON asistente_textil.pedido        TO 'rol_planeamiento';
GRANT SELECT, INSERT, UPDATE ON asistente_textil.pedido_avance TO 'rol_planeamiento';
GRANT SELECT, UPDATE (estado) ON asistente_textil.incidencia   TO 'rol_planeamiento';
GRANT SELECT ON asistente_textil.v_pedido_estado           TO 'rol_planeamiento';
GRANT SELECT ON asistente_textil.v_consultas_sin_respuesta TO 'rol_planeamiento';
-- (sin acceso a usuario_app, consulta ni auditoria: datos fuera de su perfil, RNF02)

-- ---------- APPS SCRIPT: solo la API, ninguna tabla ------------------
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_buscar_procedimiento    TO 'rol_appscript';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_consultar_pedido        TO 'rol_appscript';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_tipos_incidencia TO 'rol_appscript';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_registrar_incidencia    TO 'rol_appscript';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_identificar TO 'rol_appscript';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_resumen TO 'rol_appscript';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_ordenes TO 'rol_appscript';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_listar_procedimientos TO 'rol_appscript';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_historial_pedido TO 'rol_appscript';
GRANT EXECUTE ON PROCEDURE asistente_textil.sp_app_mis_incidencias TO 'rol_appscript';

-- ---------- CUENTAS (CAMBIAR LAS CONTRASEÑAS ANTES DE USAR) ----------
DROP USER IF EXISTS 'admin_ana'@'%', 'plan_luis'@'%', 'svc_appscript'@'%';

CREATE USER 'admin_ana'@'%' IDENTIFIED BY 'Admin#Textil2026'
;
  -- MariaDB no tiene FAILED_LOGIN_ATTEMPTS por cuenta: el bloqueo por intentos
  -- fallidos se configura en el servidor (ver nota al final del archivo).
CREATE USER 'plan_luis'@'%' IDENTIFIED BY 'Plan#Textil2026';
CREATE USER 'svc_appscript'@'%' IDENTIFIED BY 'Svc#AppScript2026';
  -- En producción: REQUIRE SSL y limitar el host a los rangos de IP de Google.

GRANT 'rol_administrador' TO 'admin_ana'@'%';
GRANT 'rol_planeamiento'  TO 'plan_luis'@'%';
GRANT 'rol_appscript'     TO 'svc_appscript'@'%';
SET DEFAULT ROLE 'rol_administrador' FOR 'admin_ana'@'%';
SET DEFAULT ROLE 'rol_planeamiento'  FOR 'plan_luis'@'%';
SET DEFAULT ROLE 'rol_appscript'     FOR 'svc_appscript'@'%';
FLUSH PRIVILEGES;
USE asistente_textil;
-- =====================================================================
-- 9.1 INTEGRACIÓN CON GOOGLE SHEETS (TDV Connect v3)
--     La app del operario guarda en una Hoja de cálculo de Google. El
--     Administrador importa en Workbench el archivo .sql que genera el menú
--     "TDV Connect → Exportar a MySQL". Las filas importadas pasan por los
--     triggers de esta base: la auditoría MySQL registra quién importó.
--     La bitácora de la hoja se copia en auditoria_hoja (solo inserción).
-- =====================================================================
USE asistente_textil;
CREATE TABLE auditoria_hoja (
  id_auditoria BIGINT UNSIGNED PRIMARY KEY,           -- mismo id que en la hoja
  tabla        VARCHAR(40) NOT NULL,
  operacion    VARCHAR(12) NOT NULL,                  -- INSERT, UPDATE, CARGA, ALERTA
  id_registro  VARCHAR(40) NULL,
  datos_antes  TEXT NULL,
  datos_despues TEXT NULL,
  usuario_google VARCHAR(120) NOT NULL,              -- cuenta Google que ejecutó o editó
  usuario_app  VARCHAR(120) NULL,                     -- "código de fotocheck · nombre"
  origen       VARCHAR(20) NOT NULL,                  -- APPS_SCRIPT u HOJA_CALCULO
  id_conexion  VARCHAR(40) NULL,
  fecha        VARCHAR(30) NOT NULL,
  hash_anterior CHAR(64) NULL,
  hash_actual  CHAR(64) NOT NULL,
  importado_por VARCHAR(100) NOT NULL DEFAULT '',          -- lo llena el trigger (cuenta real)
  importado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY ix_audh_fecha (fecha)
) ENGINE=InnoDB;

DELIMITER $$
-- Quién importó: siempre la cuenta real de la sesión (no se puede falsificar)
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_auditoria_hoja_bi
BEFORE INSERT ON auditoria_hoja FOR EACH ROW
  SET NEW.importado_por = LEFT(USER(), 100)$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_auditoria_hoja_no_update
BEFORE UPDATE ON auditoria_hoja FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AUDITORIA: los registros de auditoría no se pueden modificar'$$
CREATE DEFINER='owner_textil'@'localhost' TRIGGER trg_auditoria_hoja_no_delete
BEFORE DELETE ON auditoria_hoja FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AUDITORIA: los registros de auditoría no se pueden eliminar'$$
DELIMITER ;

-- El Administrador importa: puede agregar ingresos y bitácora de la hoja, nunca editarlos.
GRANT INSERT ON asistente_textil.acceso_app     TO 'rol_administrador';
GRANT INSERT ON asistente_textil.auditoria_hoja TO 'rol_administrador';

-- =====================================================================
-- 10. DATOS SIMULADOS (el reto prohíbe conectarse a sistemas reales)
--     Empresa textil exportadora ficticia, fecha de corte 14/12/2026.
--     Secuencia lógica: hilado -> tejido -> teñido -> corte -> (estampado)
--     -> costura -> acabados -> calidad -> empaque -> despacho. Las fechas
--     de avance, incidencias y consultas siguen ese orden.
--     Generado con datos_textiles.py (semilla fija: siempre los mismos datos).
-- =====================================================================
-- Áreas: 9 etapas del flujo productivo y 3 de soporte. orden_proceso = secuencia en planta (12 registros)
INSERT INTO area (nombre, orden_proceso) VALUES
 ('Tejeduría', 10),
 ('Tintorería', 20),
 ('Corte', 30),
 ('Costura', 50),
 ('Acabados', 60),
 ('Empaque', 80),
 ('Almacén de Hilados', 5),
 ('Estampado y Bordado', 40),
 ('Control de Calidad', 70),
 ('Despacho', 90),
 ('Mantenimiento', 95),
 ('Planeamiento y Control', 99);

-- Matriz de responsables: jefes de área, supervisores por turno y roles de apoyo (50 registros)
INSERT INTO rol_responsable (nombre, id_area, es_jefe_area, contacto) VALUES
 ('Jefe de Tejeduría', 1, TRUE, 'Anexo 201 · tejeduria@textil-demo.pe'),
 ('Jefe de Tintorería', 2, TRUE, 'Anexo 202 · tintoreria@textil-demo.pe'),
 ('Jefe de Corte', 3, TRUE, 'Anexo 203 · corte@textil-demo.pe'),
 ('Jefe de Costura', 4, TRUE, 'Anexo 204 · costura@textil-demo.pe'),
 ('Jefe de Acabados', 5, TRUE, 'Anexo 205 · acabados@textil-demo.pe'),
 ('Jefe de Empaque', 6, TRUE, 'Anexo 206 · empaque@textil-demo.pe'),
 ('Analista de Planeamiento', 12, FALSE, 'Anexo 110 · planeamiento@textil-demo.pe'),
 ('Jefe de Calidad', 9, TRUE, 'Anexo 120 · calidad@textil-demo.pe'),
 ('Jefe de Mantenimiento', 11, TRUE, 'Anexo 130 · mantenimiento@textil-demo.pe'),
 ('Supervisor de Seguridad y Salud', NULL, FALSE, 'Anexo 140 · sst@textil-demo.pe'),
 ('Jefe de Almacén de Hilados', 7, TRUE, 'Anexo 200 · almacen@textil-demo.pe'),
 ('Jefe de Estampado y Bordado', 8, TRUE, 'Anexo 207 · estampado@textil-demo.pe'),
 ('Jefe de Despacho', 10, TRUE, 'Anexo 208 · despacho@textil-demo.pe'),
 ('Jefe de Planeamiento', 12, TRUE, 'Anexo 111 · jefe.planeamiento@textil-demo.pe'),
 ('Supervisor de Tejeduría turno A', 1, FALSE, 'Anexo 301 · sup.tejeduria.a@textil-demo.pe'),
 ('Supervisor de Tejeduría turno B', 1, FALSE, 'Anexo 302 · sup.tejeduria.b@textil-demo.pe'),
 ('Supervisor de Tejeduría turno C', 1, FALSE, 'Anexo 303 · sup.tejeduria.c@textil-demo.pe'),
 ('Supervisor de Tintorería turno A', 2, FALSE, 'Anexo 304 · sup.tintoreria.a@textil-demo.pe'),
 ('Supervisor de Tintorería turno B', 2, FALSE, 'Anexo 305 · sup.tintoreria.b@textil-demo.pe'),
 ('Supervisor de Tintorería turno C', 2, FALSE, 'Anexo 306 · sup.tintoreria.c@textil-demo.pe'),
 ('Supervisor de Corte turno A', 3, FALSE, 'Anexo 307 · sup.corte.a@textil-demo.pe'),
 ('Supervisor de Corte turno B', 3, FALSE, 'Anexo 308 · sup.corte.b@textil-demo.pe'),
 ('Supervisor de Corte turno C', 3, FALSE, 'Anexo 309 · sup.corte.c@textil-demo.pe'),
 ('Supervisor de Estampado y Bordado turno A', 8, FALSE, 'Anexo 310 · sup.estampado.a@textil-demo.pe'),
 ('Supervisor de Estampado y Bordado turno B', 8, FALSE, 'Anexo 311 · sup.estampado.b@textil-demo.pe'),
 ('Supervisor de Costura turno A', 4, FALSE, 'Anexo 312 · sup.costura.a@textil-demo.pe'),
 ('Supervisor de Costura turno B', 4, FALSE, 'Anexo 313 · sup.costura.b@textil-demo.pe'),
 ('Supervisor de Costura turno C', 4, FALSE, 'Anexo 314 · sup.costura.c@textil-demo.pe'),
 ('Supervisor de Acabados turno A', 5, FALSE, 'Anexo 315 · sup.acabados.a@textil-demo.pe'),
 ('Supervisor de Acabados turno B', 5, FALSE, 'Anexo 316 · sup.acabados.b@textil-demo.pe'),
 ('Supervisor de Acabados turno C', 5, FALSE, 'Anexo 317 · sup.acabados.c@textil-demo.pe'),
 ('Supervisor de Control de Calidad turno A', 9, FALSE, 'Anexo 318 · sup.control.a@textil-demo.pe'),
 ('Supervisor de Control de Calidad turno B', 9, FALSE, 'Anexo 319 · sup.control.b@textil-demo.pe'),
 ('Supervisor de Control de Calidad turno C', 9, FALSE, 'Anexo 320 · sup.control.c@textil-demo.pe'),
 ('Supervisor de Empaque turno A', 6, FALSE, 'Anexo 321 · sup.empaque.a@textil-demo.pe'),
 ('Supervisor de Empaque turno B', 6, FALSE, 'Anexo 322 · sup.empaque.b@textil-demo.pe'),
 ('Supervisor de Empaque turno C', 6, FALSE, 'Anexo 323 · sup.empaque.c@textil-demo.pe'),
 ('Supervisor de Despacho turno A', 10, FALSE, 'Anexo 324 · sup.despacho.a@textil-demo.pe'),
 ('Supervisor de Despacho turno B', 10, FALSE, 'Anexo 325 · sup.despacho.b@textil-demo.pe'),
 ('Colorista de Laboratorio', 2, FALSE, 'Anexo 221 · laboratorio@textil-demo.pe'),
 ('Técnico Mecánico de Turno', 11, FALSE, 'Anexo 131 · mecanico@textil-demo.pe'),
 ('Técnico Electricista', 11, FALSE, 'Anexo 132 · electricista@textil-demo.pe'),
 ('Inspector de Calidad Final', 9, FALSE, 'Anexo 121 · auditoria.final@textil-demo.pe'),
 ('Programador de Producción', 12, FALSE, 'Anexo 112 · programacion@textil-demo.pe'),
 ('Médico Ocupacional', NULL, FALSE, 'Anexo 141 · topico@textil-demo.pe'),
 ('Coordinador de Logística de Exportación', 10, FALSE, 'Anexo 209 · exportaciones@textil-demo.pe'),
 ('Ingeniero de Procesos', NULL, FALSE, 'Anexo 113 · procesos@textil-demo.pe'),
 ('Jefe de Recursos Humanos', NULL, FALSE, 'Anexo 150 · rrhh@textil-demo.pe'),
 ('Analista de Sistemas (TI)', NULL, FALSE, 'Anexo 160 · soporte.ti@textil-demo.pe'),
 ('Brigadista de Emergencias', NULL, FALSE, 'Anexo 142 · brigada@textil-demo.pe');

-- Trabajadores: fotocheck TDV-0001xx operarios, TDV-0002xx supervisores; 2 inactivos (cesados); varios operarios sin correo (50 registros)
INSERT INTO usuario_app (codigo_fotocheck, email, nombre, perfil, id_area, activo, creado_en) VALUES
 ('TDV-000101', 'operario.tintoreria@textil-demo.pe', 'Carlos Quispe', 'OPERARIO', 2, TRUE, '2026-03-01 08:00:00'),
 ('TDV-000102', 'operario.costura@textil-demo.pe', 'María Huamán', 'OPERARIO', 4, TRUE, '2026-03-05 08:00:00'),
 ('TDV-000201', 'supervisor.costura@textil-demo.pe', 'Rosa Tasayco', 'SUPERVISOR', 4, TRUE, '2026-03-09 08:00:00'),
 ('TDV-000202', 'supervisor.corte@textil-demo.pe', 'Jorge Pachas', 'SUPERVISOR', 3, TRUE, '2026-03-13 08:00:00'),
 ('TDV-000103', 'operario.tejeduria@textil-demo.pe', 'Luis Cahua', 'OPERARIO', 1, TRUE, '2026-03-17 08:00:00'),
 ('TDV-000104', NULL, 'Pedro Mendoza', 'OPERARIO', 4, TRUE, '2026-03-21 08:00:00'),
 ('TDV-000105', 'ana.ramos@textil-demo.pe', 'Ana Ramos', 'OPERARIO', 1, TRUE, '2026-03-25 08:00:00'),
 ('TDV-000106', NULL, 'José Hernández', 'OPERARIO', 2, TRUE, '2026-03-29 08:00:00'),
 ('TDV-000107', NULL, 'Lucía Cartagena', 'OPERARIO', 3, TRUE, '2026-04-02 08:00:00'),
 ('TDV-000108', 'miguel.torres@textil-demo.pe', 'Miguel Torres', 'OPERARIO', 8, TRUE, '2026-04-06 08:00:00'),
 ('TDV-000203', 'carmen.mendoza@textil-demo.pe', 'Carmen Mendoza', 'SUPERVISOR', 4, TRUE, '2026-04-10 08:00:00'),
 ('TDV-000109', NULL, 'Jhon Rojas', 'OPERARIO', 4, TRUE, '2026-04-14 08:00:00'),
 ('TDV-000110', 'elena.huarcaya@textil-demo.pe', 'Elena Huarcaya', 'OPERARIO', 4, TRUE, '2026-04-18 08:00:00'),
 ('TDV-000111', NULL, 'Raúl Pisconte', 'OPERARIO', 5, TRUE, '2026-04-22 08:00:00'),
 ('TDV-000112', NULL, 'Sofía Levano', 'OPERARIO', 9, TRUE, '2026-04-26 08:00:00'),
 ('TDV-000204', 'victor.yataco@textil-demo.pe', 'Víctor Yataco', 'SUPERVISOR', 6, TRUE, '2026-04-30 08:00:00'),
 ('TDV-000113', NULL, 'Gladys Ormeño', 'OPERARIO', 10, TRUE, '2026-05-04 08:00:00'),
 ('TDV-000114', NULL, 'César Sotelo', 'OPERARIO', 7, TRUE, '2026-05-08 08:00:00'),
 ('TDV-000115', 'yeni.bendezu@textil-demo.pe', 'Yeni Bendezú', 'OPERARIO', 1, TRUE, '2026-05-12 08:00:00'),
 ('TDV-000116', NULL, 'Wilmer Muñante', 'OPERARIO', 2, TRUE, '2026-05-16 08:00:00'),
 ('TDV-000205', 'flor.avalos@textil-demo.pe', 'Flor Avalos', 'SUPERVISOR', 3, TRUE, '2026-05-20 08:00:00'),
 ('TDV-000117', 'hugo.matta@textil-demo.pe', 'Hugo Matta', 'OPERARIO', 8, TRUE, '2026-05-24 08:00:00'),
 ('TDV-000118', NULL, 'Diana Uribe', 'OPERARIO', 4, TRUE, '2026-05-28 08:00:00'),
 ('TDV-000119', NULL, 'Óscar Saravia', 'OPERARIO', 4, FALSE, '2026-06-01 08:00:00'),
 ('TDV-000120', 'rocio.cabrera@textil-demo.pe', 'Rocío Cabrera', 'OPERARIO', 4, TRUE, '2026-06-05 08:00:00'),
 ('TDV-000206', 'martin.napa@textil-demo.pe', 'Martín Napa', 'SUPERVISOR', 5, TRUE, '2026-06-09 08:00:00'),
 ('TDV-000121', NULL, 'Liz Lévano', 'OPERARIO', 9, TRUE, '2026-06-13 08:00:00'),
 ('TDV-000122', 'edwin.hernandez@textil-demo.pe', 'Edwin Hernández', 'OPERARIO', 6, TRUE, '2026-06-17 08:00:00'),
 ('TDV-000123', NULL, 'Karina Chacaltana', 'OPERARIO', 10, TRUE, '2026-06-21 08:00:00'),
 ('TDV-000124', NULL, 'Julio Donayre', 'OPERARIO', 7, TRUE, '2026-06-25 08:00:00'),
 ('TDV-000207', 'noemi.pena@textil-demo.pe', 'Noemí Peña', 'SUPERVISOR', 1, TRUE, '2026-06-29 08:00:00'),
 ('TDV-000125', NULL, 'Ángel Magallanes', 'OPERARIO', 2, TRUE, '2026-07-03 08:00:00'),
 ('TDV-000126', NULL, 'Milagros Quintana', 'OPERARIO', 3, TRUE, '2026-07-07 08:00:00'),
 ('TDV-000127', 'ronald.arce@textil-demo.pe', 'Ronald Arce', 'OPERARIO', 8, TRUE, '2026-07-11 08:00:00'),
 ('TDV-000128', NULL, 'Pilar Galindo', 'OPERARIO', 4, TRUE, '2026-07-15 08:00:00'),
 ('TDV-000208', 'fredy.vasquez@textil-demo.pe', 'Fredy Vasquez', 'SUPERVISOR', 4, TRUE, '2026-07-19 08:00:00'),
 ('TDV-000129', 'sandra.carbajal@textil-demo.pe', 'Sandra Carbajal', 'OPERARIO', 4, TRUE, '2026-07-23 08:00:00'),
 ('TDV-000130', NULL, 'Iván Palomino', 'OPERARIO', 5, TRUE, '2026-07-27 08:00:00'),
 ('TDV-000131', NULL, 'Nancy Cuya', 'OPERARIO', 9, TRUE, '2026-07-31 08:00:00'),
 ('TDV-000132', 'alberto.tipiani@textil-demo.pe', 'Alberto Tipiani', 'OPERARIO', 6, FALSE, '2026-08-04 08:00:00'),
 ('TDV-000209', 'gabriela.ventura@textil-demo.pe', 'Gabriela Ventura', 'SUPERVISOR', 10, TRUE, '2026-08-08 08:00:00'),
 ('TDV-000133', NULL, 'Hernán Alarcón', 'OPERARIO', 7, TRUE, '2026-08-12 08:00:00'),
 ('TDV-000134', 'paola.pachas@textil-demo.pe', 'Paola Pachas', 'OPERARIO', 1, TRUE, '2026-08-16 08:00:00'),
 ('TDV-000135', NULL, 'Renzo Tasayco', 'OPERARIO', 2, TRUE, '2026-08-20 08:00:00'),
 ('TDV-000136', NULL, 'Beatriz Gutiérrez', 'OPERARIO', 3, TRUE, '2026-08-24 08:00:00'),
 ('TDV-000210', 'wilfredo.mayuri@textil-demo.pe', 'Wilfredo Mayuri', 'SUPERVISOR', 8, TRUE, '2026-08-28 08:00:00'),
 ('TDV-000137', NULL, 'Katherine Anchante', 'OPERARIO', 4, TRUE, '2026-09-01 08:00:00'),
 ('TDV-000138', NULL, 'Samuel Félix', 'OPERARIO', 4, TRUE, '2026-09-05 08:00:00'),
 ('TDV-000139', 'irene.hijar@textil-demo.pe', 'Irene Hijar', 'OPERARIO', 4, TRUE, '2026-09-09 08:00:00'),
 ('TDV-000140', NULL, 'Nilton Ochoa', 'OPERARIO', 5, TRUE, '2026-09-13 08:00:00');

-- Fuentes documentales: versiones vigentes y anteriores (histórico para RF04) (50 registros)
INSERT INTO fuente_documento (titulo, tipo, version, fecha_publicacion, ubicacion) VALUES
 ('Manual de Tintorería Reactiva', 'MANUAL', '3.1', '2026-08-15', '/docs/tintoreria/manual_v3.1.pdf'),
 ('Instructivo de Corte y Tendido', 'INSTRUCTIVO', '2.0', '2026-06-01', '/docs/corte/instructivo_v2.pdf'),
 ('Ficha Técnica de Costura Polo Piqué', 'FICHA_TECNICA', '1.4', '2026-09-20', '/docs/costura/ficha_polo_v1.4.pdf'),
 ('Política de Seguridad en Planta', 'POLITICA', '5.0', '2026-01-10', '/docs/sst/politica_v5.pdf'),
 ('Sistema de Planeamiento (simulado)', 'SISTEMA', '2026.12', '2026-12-01', 'ERP-PLAN-DEMO'),
 ('Manual de Tintorería Reactiva', 'MANUAL', '2.5', '2025-03-10', '/docs/tintoreria/manualdetintoreriareacti_v2.5.pdf'),
 ('Manual de Tintorería Reactiva', 'MANUAL', '3.0', '2026-02-02', '/docs/tintoreria/manualdetintoreriareacti_v3.0.pdf'),
 ('Instructivo de Corte y Tendido', 'INSTRUCTIVO', '1.3', '2025-05-20', '/docs/corte/instructivodecorteytendi_v1.3.pdf'),
 ('Ficha Técnica de Costura Polo Piqué', 'FICHA_TECNICA', '1.2', '2025-11-04', '/docs/costura/fichatecnicadecosturapol_v1.2.pdf'),
 ('Ficha Técnica de Costura Polo Piqué', 'FICHA_TECNICA', '1.3', '2026-04-18', '/docs/costura/fichatecnicadecosturapol_v1.3.pdf'),
 ('Política de Seguridad en Planta', 'POLITICA', '4.2', '2025-01-15', '/docs/sst/politicadeseguridadenpla_v4.2.pdf'),
 ('Sistema de Planeamiento (simulado)', 'SISTEMA', '2026.10', '2026-10-01', '/docs/erp/sistemadeplaneamiento(si_v2026.10.pdf'),
 ('Sistema de Planeamiento (simulado)', 'SISTEMA', '2026.11', '2026-11-02', '/docs/erp/sistemadeplaneamiento(si_v2026.11.pdf'),
 ('Manual de Tejeduría Circular', 'MANUAL', '1.0', '2025-07-01', '/docs/tejeduria/manualdetejeduriacircula_v1.0.pdf'),
 ('Manual de Tejeduría Circular', 'MANUAL', '2.0', '2026-05-12', '/docs/tejeduria/manualdetejeduriacircula_v2.0.pdf'),
 ('Instructivo de Cambio de Hilado', 'INSTRUCTIVO', '1.1', '2026-03-08', '/docs/tejeduria/instructivodecambiodehil_v1.1.pdf'),
 ('Ficha Técnica de Tejido Jersey 30/1', 'FICHA_TECNICA', '1.0', '2026-02-20', '/docs/tejeduria/fichatecnicadetejidojers_v1.0.pdf'),
 ('Ficha Técnica de Tejido Piqué 24/1', 'FICHA_TECNICA', '1.0', '2026-02-20', '/docs/tejeduria/fichatecnicadetejidopiqu_v1.0.pdf'),
 ('Manual de Laboratorio de Color', 'MANUAL', '1.5', '2026-01-25', '/docs/tintoreria/manualdelaboratoriodecol_v1.5.pdf'),
 ('Instructivo de Secado y Rameado', 'INSTRUCTIVO', '2.1', '2026-06-30', '/docs/tintoreria/instructivodesecadoyrame_v2.1.pdf'),
 ('Instructivo de Tizado y Optimización de Trazo', 'INSTRUCTIVO', '1.0', '2025-09-01', '/docs/corte/instructivodetizadoyopti_v1.0.pdf'),
 ('Instructivo de Tizado y Optimización de Trazo', 'INSTRUCTIVO', '1.2', '2026-07-14', '/docs/corte/instructivodetizadoyopti_v1.2.pdf'),
 ('Instructivo de Habilitado y Numerado de Piezas', 'INSTRUCTIVO', '1.0', '2026-03-03', '/docs/corte/instructivodehabilitadoy_v1.0.pdf'),
 ('Manual de Estampado Serigráfico', 'MANUAL', '1.0', '2025-10-10', '/docs/estampado/manualdeestampadoserigra_v1.0.pdf'),
 ('Manual de Estampado Serigráfico', 'MANUAL', '1.1', '2026-08-08', '/docs/estampado/manualdeestampadoserigra_v1.1.pdf'),
 ('Instructivo de Bordado Computarizado', 'INSTRUCTIVO', '1.0', '2026-04-04', '/docs/estampado/instructivodebordadocomp_v1.0.pdf'),
 ('Ficha Técnica de Costura Camiseta Pima', 'FICHA_TECNICA', '2.0', '2026-05-05', '/docs/costura/fichatecnicadecosturacam_v2.0.pdf'),
 ('Ficha Técnica de Costura Sudadera', 'FICHA_TECNICA', '1.1', '2026-07-07', '/docs/costura/fichatecnicadecosturasud_v1.1.pdf'),
 ('Manual de Balance de Línea de Costura', 'MANUAL', '1.0', '2026-01-12', '/docs/costura/manualdebalancedelineade_v1.0.pdf'),
 ('Instructivo de Planchado y Vaporizado', 'INSTRUCTIVO', '1.4', '2026-06-06', '/docs/acabados/instructivodeplanchadoyv_v1.4.pdf'),
 ('Instructivo de Etiquetado y Hangtag', 'INSTRUCTIVO', '2.0', '2026-09-09', '/docs/acabados/instructivodeetiquetadoy_v2.0.pdf'),
 ('Manual de Inspección AQL 2.5', 'MANUAL', '3.0', '2025-12-01', '/docs/calidad/manualdeinspeccionaql2.5_v3.0.pdf'),
 ('Manual de Inspección AQL 2.5', 'MANUAL', '3.1', '2026-10-15', '/docs/calidad/manualdeinspeccionaql2.5_v3.1.pdf'),
 ('Instructivo de Medición de Prendas', 'INSTRUCTIVO', '1.2', '2026-02-14', '/docs/calidad/instructivodemediciondep_v1.2.pdf'),
 ('Instructivo de Empaque por Talla y Color', 'INSTRUCTIVO', '1.3', '2026-05-25', '/docs/empaque/instructivodeempaqueport_v1.3.pdf'),
 ('Manual de Despacho de Exportación', 'MANUAL', '2.2', '2026-04-21', '/docs/despacho/manualdedespachodeexport_v2.2.pdf'),
 ('Instructivo de Recepción de Hilados', 'INSTRUCTIVO', '1.0', '2026-01-05', '/docs/almacen/instructivoderecepcionde_v1.0.pdf'),
 ('Plan de Mantenimiento Preventivo 2026', 'POLITICA', '1.0', '2026-01-02', '/docs/mantenimiento/plandemantenimientopreve_v1.0.pdf'),
 ('Manual de Máquinas de Costura', 'MANUAL', '1.6', '2026-03-30', '/docs/mantenimiento/manualdemaquinasdecostur_v1.6.pdf'),
 ('Reglamento Interno de Seguridad y Salud en el Trabajo', 'POLITICA', '2026', '2026-01-20', '/docs/sst/reglamentointernodesegur_v2026.pdf'),
 ('Plan de Respuesta ante Emergencias', 'POLITICA', '3.0', '2026-02-10', '/docs/sst/planderespuestaanteemerg_v3.0.pdf'),
 ('Instructivo de Manejo de Productos Químicos', 'INSTRUCTIVO', '1.2', '2026-03-15', '/docs/sst/instructivodemanejodepro_v1.2.pdf'),
 ('Procedimiento de Programación de Producción', 'MANUAL', '1.0', '2026-06-15', '/docs/planeamiento/procedimientodeprogramac_v1.0.pdf'),
 ('Ficha Técnica de Costura Polo Manga Larga', 'FICHA_TECNICA', '1.0', '2026-03-21', '/docs/costura/fichatecnicadecosturapol_v1.0.pdf'),
 ('Ficha Técnica de Costura Vestido Jersey', 'FICHA_TECNICA', '1.0', '2026-08-02', '/docs/costura/fichatecnicadecosturaves_v1.0.pdf'),
 ('Ficha Técnica de Prenda Deportiva', 'FICHA_TECNICA', '1.1', '2026-06-11', '/docs/costura/fichatecnicadeprendadepo_v1.1.pdf'),
 ('Manual de Acabados Textiles', 'MANUAL', '2.0', '2025-08-19', '/docs/acabados/manualdeacabadostextiles_v2.0.pdf'),
 ('Instructivo de Uso de Espectrofotómetro', 'INSTRUCTIVO', '1.0', '2026-01-28', '/docs/tintoreria/instructivodeusodeespect_v1.0.pdf'),
 ('Matriz de Responsables por Incidencia', 'POLITICA', '2.0', '2026-09-01', '/docs/gestion/matrizderesponsablespori_v2.0.pdf'),
 ('Registro de Inspección de Calidad (simulado)', 'SISTEMA', '2026.12', '2026-12-01', 'QMS-DEMO');

-- Procedimientos operativos vigentes por área (50 registros)
INSERT INTO procedimiento (codigo, titulo, id_area, contenido, palabras_clave, id_fuente, version, fecha_vigencia) VALUES
 ('PRO-TIN-001', 'Preparación del baño de teñido reactivo', 2, '1) Verificar receta en la orden. 2) Pesar colorante y auxiliares. 3) Cargar agua a 40 °C con relación de baño 1:8. 4) Agregar sal en 3 partes. 5) Subir a 60 °C y dosificar álcali en 30 min.', 'teñido tinte colorante baño receta temperatura reactivo', 1, '3.1', '2026-08-15'),
 ('PRO-TIN-002', 'Control de tono contra estándar', 2, '1) Tomar muestra al término del agotamiento. 2) Secar y comparar en cabina de luz D65. 3) Si Delta E > 1, informar al Jefe de Tintorería antes de corregir.', 'tono color estándar cabina luz delta reproceso', 1, '3.1', '2026-08-15'),
 ('PRO-COR-001', 'Tendido y corte de tela tubular', 3, '1) Reposar la tela 24 h. 2) Tender sin tensión, alineando orillos. 3) Verificar ancho útil. 4) Marcar con trazo aprobado. 5) Cortar con cuchilla vertical.', 'corte tendido tela tizado molde trazo cuchilla', 2, '2.0', '2026-06-01'),
 ('PRO-COS-001', 'Calibración de máquina remalladora', 4, '1) Apagar y bloquear la máquina. 2) Verificar tensión de hilos con muestra. 3) Ajustar diferencial según ficha técnica. 4) Coser muestra de 20 cm y validar con supervisor.', 'remalladora remallado máquina tensión hilo puntada calibrar', 3, '1.4', '2026-09-20'),
 ('PRO-COS-002', 'Pegado de cuello en polo piqué', 4, '1) Revisar piezas de cuello y tapeta. 2) Fijar cuello con recubridora. 3) Controlar simetría con plantilla. 4) Registrar defectos en hoja de control.', 'cuello polo piqué costura tapeta recubridora', 3, '1.4', '2026-09-20'),
 ('PRO-SST-001', 'Bloqueo de energía antes de mantenimiento', 4, '1) Avisar al supervisor. 2) Apagar y desconectar la máquina. 3) Colocar candado y tarjeta. 4) Verificar energía cero. Nunca retirar un candado ajeno.', 'seguridad bloqueo candado tarjeta energía mantenimiento accidente', 4, '5.0', '2026-01-10'),
 ('PRO-ALM-001', 'Recepción e inspección de hilados', 7, '1) Verificar guía y orden de compra. 2) Pesar conos por lote. 3) Revisar título y humedad con muestra. 4) Rotular lote y registrar en kardex.', 'hilado recepción lote conos peso kardex', 37, '1.0', '2026-01-05'),
 ('PRO-ALM-002', 'Despacho de hilado a tejeduría', 7, '1) Revisar requerimiento de la orden. 2) Entregar primero el lote más antiguo (PEPS). 3) Registrar salida con número de pedido.', 'despacho hilado salida requerimiento lote', 37, '1.0', '2026-01-05'),
 ('PRO-ALM-003', 'Control de humedad del almacén', 7, '1) Leer el higrómetro al inicio de cada turno. 2) Mantener humedad entre 55 % y 65 %. 3) Reportar valores fuera de rango al jefe.', 'humedad higrómetro almacén condiciones hilado', 37, '1.0', '2026-01-05'),
 ('PRO-TEJ-001', 'Montaje de hilado en máquina circular', 1, '1) Confirmar ficha de tejido. 2) Colocar conos en fileta según título. 3) Pasar hilos por guías y alimentadores positivos. 4) Ajustar tensión de entrada.', 'montaje hilado circular fileta alimentador tensión', 15, '2.0', '2026-05-12'),
 ('PRO-TEJ-002', 'Cambio de hilado por nuevo pedido', 1, '1) Terminar el rollo en curso. 2) Retirar conos y limpiar fileta. 3) Montar el nuevo lote. 4) Tejer 2 m de prueba y validar densidad.', 'cambio hilado pedido lote prueba densidad', 16, '1.1', '2026-03-08'),
 ('PRO-TEJ-003', 'Control de densidad y gramaje del tejido', 1, '1) Cortar muestra circular de 100 cm². 2) Pesar en balanza analítica. 3) Comparar con ficha (±3 %). 4) Si está fuera de rango, ajustar longitud de malla.', 'gramaje densidad peso tejido muestra malla', 17, '1.0', '2026-02-20'),
 ('PRO-TEJ-004', 'Corrección de agujeros y carreras', 1, '1) Detener la máquina. 2) Ubicar la aguja dañada. 3) Reemplazar aguja y lengüeta. 4) Marcar el defecto en el rollo.', 'agujero carrera aguja defecto tejido máquina', 15, '2.0', '2026-05-12'),
 ('PRO-TEJ-005', 'Tejido de piqué para polos', 1, '1) Usar hilado 24/1 peinado. 2) Configurar levas de piqué. 3) Verificar gramaje 220 g/m². 4) Rotular rollos con pedido y lote.', 'piqué polo tejido levas gramaje', 18, '1.0', '2026-02-20'),
 ('PRO-TIN-003', 'Descrude y preblanqueo de tejido', 2, '1) Cargar tejido crudo. 2) Agregar detergente y peróxido. 3) Tratar a 98 °C por 40 min. 4) Enjuagar y neutralizar.', 'descrude preblanqueo crudo peróxido blanqueo', 7, '3.0', '2026-02-02'),
 ('PRO-TIN-004', 'Preparación de receta en laboratorio', 2, '1) Leer estándar del cliente. 2) Formular en espectrofotómetro. 3) Teñir muestra de 10 g. 4) Aprobar con Delta E ≤ 1.', 'receta laboratorio espectrofotómetro formulación muestra', 19, '1.5', '2026-01-25'),
 ('PRO-TIN-005', 'Reproceso por tono fuera de estándar', 2, '1) Confirmar desviación con el colorista. 2) Calcular adición o desmontaje. 3) Aplicar corrección en máquina. 4) Registrar el reproceso en la orden.', 'reproceso tono corrección desmontaje adición', 7, '3.0', '2026-02-02'),
 ('PRO-TIN-006', 'Secado y rameado de tela', 2, '1) Programar temperatura de rama a 150 °C. 2) Ajustar ancho según ficha. 3) Controlar sobrealimentación para revirado. 4) Medir encogimiento.', 'secado rama rameado ancho encogimiento', 20, '2.1', '2026-06-30'),
 ('PRO-TIN-007', 'Manejo seguro de colorantes y álcalis', 2, '1) Usar guantes de nitrilo, lentes y respirador. 2) Pesar en cabina extractora. 3) Disolver álcali sobre agua, nunca al revés. 4) Limpiar derrames con material absorbente.', 'químicos álcali colorante seguridad derrame EPP', 42, '1.2', '2026-03-15'),
 ('PRO-COR-002', 'Tizado y optimización de trazo', 3, '1) Cargar moldes aprobados en el sistema. 2) Generar trazo con eficiencia ≥ 85 %. 3) Imprimir en plóter. 4) Validar tallas con la orden.', 'tizado trazo moldes eficiencia plóter', 22, '1.2', '2026-07-14'),
 ('PRO-COR-003', 'Habilitado y numerado de piezas', 3, '1) Separar paquetes por talla. 2) Numerar piezas con etiqueta adhesiva. 3) Armar paquetes de 20 prendas. 4) Registrar ticket de paquete.', 'habilitado numerado paquetes piezas ticket talla', 23, '1.0', '2026-03-03'),
 ('PRO-COR-004', 'Afilado y cambio de cuchilla', 3, '1) Bloquear energía de la cortadora. 2) Retirar cubierta. 3) Cambiar o afilar cuchilla con guante anticorte. 4) Probar en retazo.', 'cuchilla afilado cortadora guante anticorte', 8, '1.3', '2025-05-20'),
 ('PRO-COR-005', 'Control de piezas cortadas', 3, '1) Medir 5 piezas por paquete contra molde. 2) Tolerancia ±3 mm. 3) Separar piezas con hueco o mancha. 4) Reportar mermas al supervisor.', 'medición piezas tolerancia merma molde', 8, '1.3', '2025-05-20'),
 ('PRO-EST-001', 'Preparación de pantalla serigráfica', 8, '1) Desengrasar malla. 2) Aplicar emulsión y secar. 3) Insolar con fotolito. 4) Revelar y revisar registro.', 'pantalla serigrafía emulsión insolado malla', 25, '1.1', '2026-08-08'),
 ('PRO-EST-002', 'Estampado con tinta plastisol', 8, '1) Fijar pieza en paleta. 2) Aplicar tinta con rasqueta a 75°. 3) Curar a 160 °C por 90 s. 4) Probar elasticidad y lavado.', 'estampado plastisol tinta curado rasqueta', 25, '1.1', '2026-08-08'),
 ('PRO-EST-003', 'Bordado de logo en máquina computarizada', 8, '1) Cargar diseño aprobado. 2) Colocar entretela y bastidor. 3) Verificar colores de hilo. 4) Bordar prueba y medir posición.', 'bordado logo bastidor entretela diseño', 26, '1.0', '2026-04-04'),
 ('PRO-COS-003', 'Balance de línea de costura', 4, '1) Tomar tiempos por operación. 2) Calcular minutos estándar por prenda. 3) Asignar operarios por cuello de botella. 4) Revisar cada 2 horas.', 'balance línea tiempos minutos estándar eficiencia', 29, '1.0', '2026-01-12'),
 ('PRO-COS-004', 'Costura de camiseta pima', 4, '1) Unir hombros con cinta. 2) Pegar cuello rib. 3) Pegar mangas y cerrar costados. 4) Basta de faldón con recubridora.', 'camiseta pima costura hombro manga basta', 27, '2.0', '2026-05-05'),
 ('PRO-COS-005', 'Costura de sudadera con capucha', 4, '1) Armar capucha y pasar cordón. 2) Pegar bolsillo canguro. 3) Unir mangas con remalladora 5 hilos. 4) Pegar puños y pretina.', 'sudadera capucha bolsillo puño pretina', 28, '1.1', '2026-07-07'),
 ('PRO-COS-006', 'Cambio de aguja en máquina recta', 4, '1) Apagar la máquina. 2) Aflojar tornillo de la barra. 3) Insertar aguja con ranura al frente. 4) Probar puntada en retazo.', 'aguja máquina recta cambio puntada', 39, '1.6', '2026-03-30'),
 ('PRO-COS-007', 'Control de calidad en línea', 4, '1) Revisar 7 prendas por hora por operario. 2) Marcar defecto con flecha. 3) Devolver al operario para reproceso. 4) Registrar en tablero.', 'calidad línea defecto reproceso inspección', 33, '3.1', '2026-10-15'),
 ('PRO-ACA-001', 'Planchado y vaporizado de prendas', 5, '1) Regular plancha según fibra. 2) Vaporizar sin presionar estampados. 3) Doblar con cartón guía. 4) Revisar brillo o marcas.', 'planchado vapor plancha doblado', 30, '1.4', '2026-06-06'),
 ('PRO-ACA-002', 'Colocación de etiquetas y hangtag', 5, '1) Verificar talla y composición. 2) Colocar etiqueta de cuidado. 3) Pistolear hangtag en la posición indicada. 4) Revisar código de barras del cliente.', 'etiqueta hangtag talla composición código', 31, '2.0', '2026-09-09'),
 ('PRO-ACA-003', 'Limpieza de hilos y manchas', 5, '1) Cortar hilos sueltos con tijera curva. 2) Aplicar quitamanchas solo en zona afectada. 3) Secar con aire. 4) Separar prendas con mancha persistente.', 'hilos manchas limpieza quitamanchas', 30, '1.4', '2026-06-06'),
 ('PRO-CAL-001', 'Inspección final por muestreo AQL', 9, '1) Determinar tamaño de muestra por lote. 2) Inspeccionar medidas, costuras y color. 3) Aceptar si defectos ≤ AQL 2.5. 4) Registrar resultado en el sistema.', 'inspección AQL muestreo lote aceptación', 33, '3.1', '2026-10-15'),
 ('PRO-CAL-002', 'Medición de prendas contra tabla de medidas', 9, '1) Extender prenda sin tensión. 2) Medir pecho, largo y manga. 3) Comparar con tolerancia del cliente. 4) Reportar desviaciones.', 'medidas medición tolerancia pecho largo manga', 34, '1.2', '2026-02-14'),
 ('PRO-CAL-003', 'Prueba de encogimiento y revirado', 9, '1) Marcar cuadro de 50 cm. 2) Lavar según norma del cliente. 3) Secar y medir. 4) Aceptar encogimiento ≤ 5 %.', 'encogimiento revirado lavado prueba', 33, '3.1', '2026-10-15'),
 ('PRO-CAL-004', 'Tratamiento de lote rechazado', 9, '1) Identificar lote con etiqueta roja. 2) Informar a Planeamiento y al área origen. 3) Definir reproceso con el Jefe de Calidad. 4) Reinspeccionar al 100 %.', 'rechazo lote reproceso reinspección', 33, '3.1', '2026-10-15'),
 ('PRO-EMP-001', 'Empaque por talla y color', 6, '1) Agrupar prendas según packing list. 2) Embolsar individualmente. 3) Armar caja por talla y color. 4) Pesar y rotular caja.', 'empaque caja talla color packing', 35, '1.3', '2026-05-25'),
 ('PRO-EMP-002', 'Rotulado de cajas de exportación', 6, '1) Imprimir rótulo con pedido y destino. 2) Colocar en dos caras de la caja. 3) Escanear código de caja. 4) Verificar contra packing list.', 'rótulo caja exportación código destino', 35, '1.3', '2026-05-25'),
 ('PRO-DES-001', 'Preparación de packing list y guía', 10, '1) Consolidar cajas del pedido. 2) Generar packing list desde el sistema. 3) Emitir guía de remisión. 4) Firmar conformidad con transportista.', 'packing list guía remisión transportista', 36, '2.2', '2026-04-21'),
 ('PRO-DES-002', 'Carga de contenedor', 10, '1) Inspeccionar contenedor limpio y seco. 2) Cargar por orden de packing. 3) Tomar fotos de cada fila. 4) Colocar precinto y registrar número.', 'contenedor carga precinto exportación', 36, '2.2', '2026-04-21'),
 ('PRO-MAN-001', 'Mantenimiento preventivo de máquina circular', 11, '1) Bloquear energía. 2) Limpiar pelusa con aire. 3) Lubricar cilindro y platinas. 4) Revisar agujas y registrar en la ficha.', 'preventivo circular lubricar limpieza agujas', 38, '1.0', '2026-01-02'),
 ('PRO-MAN-002', 'Atención de falla en máquina de costura', 11, '1) Recibir aviso con número de máquina. 2) Diagnosticar con el operario. 3) Reparar o cambiar por máquina de respaldo. 4) Cerrar orden de trabajo.', 'falla máquina costura reparación orden trabajo', 39, '1.6', '2026-03-30'),
 ('PRO-PLA-001', 'Programación semanal de producción', 12, '1) Revisar pedidos confirmados y fechas. 2) Asignar capacidad por área. 3) Publicar programa el viernes. 4) Ajustar diariamente según avance.', 'programación capacidad pedidos semanal', 43, '1.0', '2026-06-15'),
 ('PRO-PLA-002', 'Actualización de avance de pedidos', 12, '1) Recibir reportes de cada área al cierre de turno. 2) Registrar avance en el sistema. 3) Marcar pedidos en riesgo. 4) Informar retrasos al cliente interno.', 'avance pedidos reporte riesgo retraso', 43, '1.0', '2026-06-15'),
 ('PRO-SST-002', 'Uso de equipos de protección personal', 4, '1) Usar protector auditivo en tejeduría. 2) Guante anticorte en corte. 3) Mascarilla en tintorería. 4) Reportar EPP dañado al supervisor.', 'EPP protección guante auditivo mascarilla', 40, '2026', '2026-01-20'),
 ('PRO-SST-003', 'Actuación ante derrame químico', 2, '1) Alejar al personal. 2) Usar kit antiderrame. 3) Contener con material absorbente. 4) Avisar a Seguridad y Salud.', 'derrame químico emergencia kit', 41, '3.0', '2026-02-10'),
 ('PRO-SST-004', 'Evacuación ante sismo o incendio', 1, '1) Detener la máquina. 2) Seguir la ruta señalizada. 3) Ir al punto de reunión. 4) No regresar hasta la indicación del brigadista.', 'evacuación sismo incendio emergencia brigada', 41, '3.0', '2026-02-10'),
 ('PRO-SST-005', 'Reporte de accidente o incidente', 3, '1) Atender al lesionado y llamar al tópico. 2) Asegurar la zona. 3) Informar al supervisor en el turno. 4) Registrar el reporte en 24 h.', 'accidente incidente lesión tópico reporte', 40, '2026', '2026-01-20');

-- Pedidos de exportación en orden de liberación: despachados (ago-nov), en proceso y programados (dic) (50 registros)
INSERT INTO pedido (codigo, cliente, prenda, cantidad, fecha_entrega, id_area_actual, avance_pct, estado, id_fuente, actualizado_en) VALUES
 ('PED-2026-0061', 'Cliente Norteamérica A', 'Polo piqué hombre', 3000, '2026-09-29', 10, 100, 'DESPACHADO', 5, '2026-09-22 18:00:00'),
 ('PED-2026-0062', 'Cliente Asia H', 'Camiseta pima estampada', 8000, '2026-10-10', 10, 100, 'DESPACHADO', 5, '2026-09-30 18:00:00'),
 ('PED-2026-0063', 'Cliente Sudamérica E', 'Polo deportivo', 15000, '2026-10-08', 10, 100, 'DESPACHADO', 5, '2026-10-03 18:00:00'),
 ('PED-2026-0064', 'Cliente Europa B', 'Camiseta niño estampada', 15000, '2026-10-16', 10, 100, 'DESPACHADO', 5, '2026-10-06 18:00:00'),
 ('PED-2026-0065', 'Cliente Europa I', 'Camiseta pima', 3000, '2026-10-14', 10, 100, 'DESPACHADO', 5, '2026-10-04 18:00:00'),
 ('PED-2026-0066', 'Cliente Europa F', 'Sudadera algodón', 5000, '2026-10-20', 10, 100, 'DESPACHADO', 5, '2026-10-13 18:00:00'),
 ('PED-2026-0067', 'Cliente Europa C', 'Polo cuello V mujer', 15000, '2026-10-20', 10, 100, 'DESPACHADO', 5, '2026-10-11 18:00:00'),
 ('PED-2026-0068', 'Cliente Norteamérica J', 'Polo piqué mujer', 10000, '2026-10-28', 10, 100, 'DESPACHADO', 5, '2026-10-19 18:00:00'),
 ('PED-2026-0069', 'Cliente Norteamérica G', 'Polo manga larga', 15000, '2026-10-22', 10, 100, 'DESPACHADO', 5, '2026-10-17 18:00:00'),
 ('PED-2026-0070', 'Cliente Norteamérica D', 'Vestido jersey', 12000, '2026-10-29', 10, 100, 'DESPACHADO', 5, '2026-10-20 18:00:00'),
 ('PED-2026-0071', 'Cliente Norteamérica A', 'Polo piqué hombre', 12000, '2026-10-29', 10, 100, 'DESPACHADO', 5, '2026-10-24 18:00:00'),
 ('PED-2026-0072', 'Cliente Asia H', 'Camiseta pima estampada', 5000, '2026-11-11', 10, 100, 'DESPACHADO', 5, '2026-11-01 18:00:00'),
 ('PED-2026-0073', 'Cliente Sudamérica E', 'Polo deportivo', 2500, '2026-11-13', 10, 100, 'DESPACHADO', 5, '2026-11-04 18:00:00'),
 ('PED-2026-0074', 'Cliente Europa B', 'Camiseta niño estampada', 3000, '2026-11-12', 10, 100, 'DESPACHADO', 5, '2026-11-07 18:00:00'),
 ('PED-2026-0075', 'Cliente Europa I', 'Camiseta pima', 3000, '2026-11-15', 10, 100, 'DESPACHADO', 5, '2026-11-05 18:00:00'),
 ('PED-2026-0076', 'Cliente Europa F', 'Sudadera algodón', 6000, '2026-11-23', 10, 100, 'DESPACHADO', 5, '2026-11-14 18:00:00'),
 ('PED-2026-0077', 'Cliente Europa C', 'Polo cuello V mujer', 3000, '2026-11-19', 10, 100, 'DESPACHADO', 5, '2026-11-12 18:00:00'),
 ('PED-2026-0078', 'Cliente Norteamérica J', 'Polo piqué mujer', 12000, '2026-11-29', 10, 100, 'DESPACHADO', 5, '2026-11-20 18:00:00'),
 ('PED-2026-0079', 'Cliente Norteamérica G', 'Polo manga larga', 2500, '2026-11-28', 10, 100, 'DESPACHADO', 5, '2026-11-18 18:00:00'),
 ('PED-2026-0080', 'Cliente Norteamérica D', 'Vestido jersey', 12000, '2026-11-28', 10, 100, 'DESPACHADO', 5, '2026-11-21 18:00:00'),
 ('PED-2026-0081', 'Cliente Norteamérica A', 'Polo piqué hombre', 8000, '2026-12-02', 10, 100, 'DESPACHADO', 5, '2026-11-25 18:00:00'),
 ('PED-2026-0082', 'Cliente Asia H', 'Camiseta pima estampada', 5000, '2026-12-08', 10, 100, 'DESPACHADO', 5, '2026-12-03 18:00:00'),
 ('PED-2026-0083', 'Cliente Sudamérica E', 'Polo deportivo', 10000, '2026-12-13', 10, 100, 'DESPACHADO', 5, '2026-12-06 18:00:00'),
 ('PED-2026-0084', 'Cliente Europa B', 'Camiseta niño estampada', 6000, '2026-12-16', 10, 100, 'DESPACHADO', 5, '2026-12-09 18:00:00'),
 ('PED-2026-0085', 'Cliente Europa I', 'Camiseta pima', 8000, '2026-12-14', 10, 100, 'DESPACHADO', 5, '2026-12-07 18:00:00'),
 ('PED-2026-0086', 'Cliente Europa F', 'Sudadera algodón', 8000, '2026-12-26', 10, 98, 'TERMINADO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0087', 'Cliente Europa C', 'Polo cuello V mujer', 10000, '2026-12-24', 10, 100, 'DESPACHADO', 5, '2026-12-14 07:00:00'),
 ('PED-2026-0088', 'Cliente Norteamérica J', 'Polo piqué mujer', 15000, '2027-01-01', 9, 90.25, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0089', 'Cliente Norteamérica G', 'Polo manga larga', 3000, '2026-12-27', 6, 93.5, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0104', 'Cliente Norteamérica D', 'Camiseta pima', 15000, '2026-12-28', 5, 85.0, 'EN_PROCESO', 5, '2026-12-07 18:00:00'),
 ('PED-2026-0090', 'Cliente Norteamérica D', 'Vestido jersey', 8000, '2026-12-30', 9, 88.5, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0091', 'Cliente Norteamérica A', 'Polo piqué hombre', 3000, '2027-01-06', 5, 80.0, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0092', 'Cliente Asia H', 'Camiseta pima estampada', 15000, '2027-01-14', 4, 64.67, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0093', 'Cliente Sudamérica E', 'Polo deportivo', 15000, '2027-01-12', 4, 60.67, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0106', 'Cliente Europa F', 'Polo manga larga', 6000, '2027-01-15', 4, 62.0, 'EN_PROCESO', 5, '2026-12-09 18:00:00'),
 ('PED-2026-0094', 'Cliente Europa B', 'Camiseta niño estampada', 6000, '2027-01-15', 4, 56.67, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0107', 'Cliente Norteamérica G', 'Polo piqué mujer', 4500, '2026-12-22', 4, 48.0, 'DETENIDO', 5, '2026-12-11 18:00:00'),
 ('PED-2026-0101', 'Cliente Norteamérica A', 'Polo piqué hombre', 12000, '2027-01-20', 4, 55.0, 'EN_PROCESO', 5, '2026-12-12 18:00:00'),
 ('PED-2026-0095', 'Cliente Europa I', 'Camiseta pima', 6000, '2027-01-15', 4, 56.67, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0105', 'Cliente Sudamérica E', 'Polo deportivo', 3000, '2026-12-20', 3, 40.0, 'DETENIDO', 5, '2026-12-05 18:00:00'),
 ('PED-2026-0096', 'Cliente Europa F', 'Sudadera algodón', 12000, '2027-01-27', 8, 48.0, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0097', 'Cliente Europa C', 'Polo cuello V mujer', 4000, '2027-01-22', 4, 45, 'EN_PROCESO', 5, '2026-12-14 07:00:00'),
 ('PED-2026-0098', 'Cliente Norteamérica J', 'Polo piqué mujer', 6000, '2027-02-02', 3, 36.0, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0099', 'Cliente Norteamérica G', 'Polo manga larga', 2500, '2027-01-28', 2, 27.86, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0102', 'Cliente Europa B', 'Polo cuello V mujer', 8000, '2027-01-10', 2, 20.0, 'EN_PROCESO', 5, '2026-12-12 18:00:00'),
 ('PED-2026-0100', 'Cliente Norteamérica D', 'Vestido jersey', 8000, '2027-02-02', 2, 21.43, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0103', 'Cliente Europa C', 'Sudadera algodón', 5000, '2027-02-05', 1, 5.0, 'PROGRAMADO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0108', 'Cliente Europa C', 'Polo piqué mujer', 5000, '2027-02-23', 1, 0, 'PROGRAMADO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0109', 'Cliente Europa F', 'Sudadera algodón', 5000, '2027-02-24', 1, 0, 'PROGRAMADO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0110', 'Cliente Europa I', 'Camiseta niño estampada', 5000, '2027-02-26', 1, 0, 'PROGRAMADO', 5, '2026-12-13 18:00:00');

-- Historial de avance por etapa, en orden cronológico (359 registros)
INSERT INTO pedido_avance (registrado_en, id_pedido, id_area, avance_pct, observacion) VALUES
 ('2026-08-01 08:15:00', 1, 1, 0, 'Orden liberada a producción'),
 ('2026-08-04 08:00:00', 2, 1, 0, 'Orden liberada a producción'),
 ('2026-08-07 08:15:00', 3, 1, 0, 'Orden liberada a producción'),
 ('2026-08-09 22:30:00', 1, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-08-10 08:00:00', 4, 1, 0, 'Orden liberada a producción'),
 ('2026-08-12 22:15:00', 2, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-08-13 08:30:00', 5, 1, 0, 'Orden liberada a producción'),
 ('2026-08-15 22:45:00', 3, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-08-16 22:15:00', 1, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-08-17 08:00:00', 6, 1, 0, 'Orden liberada a producción'),
 ('2026-08-18 16:00:00', 4, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-08-19 18:45:00', 2, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-08-20 08:45:00', 7, 1, 0, 'Orden liberada a producción'),
 ('2026-08-21 17:30:00', 5, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-08-21 18:30:00', 1, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-08-22 18:30:00', 3, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-08-23 08:45:00', 8, 1, 0, 'Orden liberada a producción'),
 ('2026-08-24 18:15:00', 2, 3, 45, 'Corte completo: 400 paquetes habilitados'),
 ('2026-08-25 16:15:00', 4, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-08-25 17:15:00', 6, 1, 15, 'Tejido completo: 1100 kg en 44 rollos'),
 ('2026-08-26 08:45:00', 9, 1, 0, 'Orden liberada a producción'),
 ('2026-08-27 16:00:00', 3, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-08-28 16:45:00', 5, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-08-28 17:15:00', 7, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-08-29 08:15:00', 10, 1, 0, 'Orden liberada a producción'),
 ('2026-08-29 22:45:00', 2, 8, 50, 'Estampado/bordado terminado'),
 ('2026-08-30 18:30:00', 4, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-08-31 16:15:00', 8, 1, 15, 'Tejido completo: 2200 kg en 88 rollos'),
 ('2026-09-01 17:15:00', 6, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-09-01 18:45:00', 3, 8, 50, 'Estampado/bordado terminado'),
 ('2026-09-02 08:45:00', 11, 1, 0, 'Orden liberada a producción'),
 ('2026-09-02 16:45:00', 5, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-09-03 18:45:00', 9, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-09-04 16:45:00', 4, 8, 50, 'Estampado/bordado terminado'),
 ('2026-09-04 17:30:00', 7, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-09-05 08:15:00', 12, 1, 0, 'Orden liberada a producción'),
 ('2026-09-05 22:00:00', 1, 4, 70, 'Costura completa'),
 ('2026-09-06 18:30:00', 6, 3, 45, 'Corte completo: 250 paquetes habilitados'),
 ('2026-09-06 18:30:00', 10, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-09-07 16:15:00', 8, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-09-08 08:00:00', 13, 1, 0, 'Orden liberada a producción'),
 ('2026-09-09 22:45:00', 7, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-09-10 17:45:00', 9, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-09-10 18:30:00', 11, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-09-11 08:30:00', 14, 1, 0, 'Orden liberada a producción'),
 ('2026-09-11 17:00:00', 1, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-11 17:45:00', 6, 8, 50, 'Estampado/bordado terminado'),
 ('2026-09-12 16:30:00', 8, 3, 45, 'Corte completo: 500 paquetes habilitados'),
 ('2026-09-13 16:30:00', 10, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-09-13 18:00:00', 2, 4, 70, 'Costura completa'),
 ('2026-09-13 18:45:00', 12, 1, 15, 'Tejido completo: 1100 kg en 44 rollos'),
 ('2026-09-14 08:00:00', 15, 1, 0, 'Orden liberada a producción'),
 ('2026-09-15 16:00:00', 9, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-09-15 16:30:00', 1, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-09-16 17:00:00', 13, 1, 15, 'Tejido completo: 550 kg en 22 rollos'),
 ('2026-09-16 22:30:00', 3, 4, 70, 'Costura completa'),
 ('2026-09-17 18:00:00', 8, 8, 50, 'Estampado/bordado terminado'),
 ('2026-09-17 18:45:00', 5, 4, 70, 'Costura completa'),
 ('2026-09-17 22:15:00', 11, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-09-18 08:15:00', 16, 1, 0, 'Orden liberada a producción'),
 ('2026-09-18 16:30:00', 10, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-09-19 16:00:00', 2, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-19 18:30:00', 14, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-09-19 22:00:00', 4, 4, 70, 'Costura completa'),
 ('2026-09-19 22:15:00', 1, 6, 98, 'Empaque completo: 100 cajas'),
 ('2026-09-20 22:45:00', 12, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-09-21 08:00:00', 17, 1, 0, 'Orden liberada a producción'),
 ('2026-09-22 18:15:00', 3, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-22 18:15:00', 15, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-09-22 18:45:00', 11, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-09-22 22:45:00', 1, 10, 100, 'Despachado: contenedor precinto PE249330'),
 ('2026-09-23 16:30:00', 5, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-23 17:15:00', 13, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-09-23 22:15:00', 2, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-09-24 08:45:00', 18, 1, 0, 'Orden liberada a producción'),
 ('2026-09-24 22:15:00', 7, 4, 70, 'Costura completa'),
 ('2026-09-25 17:45:00', 4, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-25 22:45:00', 12, 3, 45, 'Corte completo: 250 paquetes habilitados'),
 ('2026-09-26 16:45:00', 3, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-09-26 16:45:00', 16, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-09-26 22:00:00', 14, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-09-26 22:15:00', 6, 4, 70, 'Costura completa'),
 ('2026-09-27 08:00:00', 19, 1, 0, 'Orden liberada a producción'),
 ('2026-09-27 17:00:00', 2, 6, 98, 'Empaque completo: 266 cajas'),
 ('2026-09-27 22:30:00', 5, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-09-28 18:45:00', 13, 3, 45, 'Corte completo: 125 paquetes habilitados'),
 ('2026-09-29 16:45:00', 17, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-09-29 17:30:00', 4, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-09-29 22:45:00', 15, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-09-30 08:45:00', 20, 1, 0, 'Orden liberada a producción'),
 ('2026-09-30 17:15:00', 12, 8, 50, 'Estampado/bordado terminado'),
 ('2026-09-30 17:30:00', 9, 4, 70, 'Costura completa'),
 ('2026-09-30 18:30:00', 7, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-30 22:00:00', 3, 6, 98, 'Empaque completo: 500 cajas'),
 ('2026-09-30 22:30:00', 2, 10, 100, 'Despachado: contenedor precinto PE826293'),
 ('2026-10-01 18:00:00', 14, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-10-01 18:15:00', 5, 6, 98, 'Empaque completo: 100 cajas'),
 ('2026-10-02 17:15:00', 8, 4, 70, 'Costura completa'),
 ('2026-10-02 17:30:00', 6, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-02 18:15:00', 18, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-10-03 16:45:00', 3, 10, 100, 'Despachado: contenedor precinto PE571224'),
 ('2026-10-03 16:45:00', 10, 4, 70, 'Costura completa'),
 ('2026-10-03 18:00:00', 13, 8, 50, 'Estampado/bordado terminado'),
 ('2026-10-03 18:45:00', 16, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-10-03 22:45:00', 4, 6, 98, 'Empaque completo: 500 cajas'),
 ('2026-10-04 08:30:00', 21, 1, 0, 'Orden liberada a producción'),
 ('2026-10-04 16:00:00', 5, 10, 100, 'Despachado: contenedor precinto PE441880'),
 ('2026-10-04 16:30:00', 15, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-10-04 22:45:00', 7, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-05 22:15:00', 19, 1, 15, 'Tejido completo: 550 kg en 22 rollos'),
 ('2026-10-06 16:15:00', 6, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-06 18:00:00', 9, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-06 18:45:00', 4, 10, 100, 'Despachado: contenedor precinto PE241920'),
 ('2026-10-06 18:45:00', 17, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-10-06 22:00:00', 14, 8, 50, 'Estampado/bordado terminado'),
 ('2026-10-07 08:15:00', 22, 1, 0, 'Orden liberada a producción'),
 ('2026-10-07 16:30:00', 11, 4, 70, 'Costura completa'),
 ('2026-10-08 16:00:00', 16, 3, 45, 'Corte completo: 300 paquetes habilitados'),
 ('2026-10-08 17:30:00', 8, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-08 18:00:00', 20, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-10-08 22:30:00', 7, 6, 98, 'Empaque completo: 500 cajas'),
 ('2026-10-09 22:15:00', 10, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-09 22:45:00', 18, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-10-10 08:30:00', 23, 1, 0, 'Orden liberada a producción'),
 ('2026-10-10 16:30:00', 9, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-10 17:00:00', 6, 6, 98, 'Empaque completo: 166 cajas'),
 ('2026-10-11 17:30:00', 7, 10, 100, 'Despachado: contenedor precinto PE590419'),
 ('2026-10-11 22:00:00', 17, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-10-12 17:15:00', 8, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-12 18:00:00', 21, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-10-12 18:30:00', 19, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-10-13 08:45:00', 24, 1, 0, 'Orden liberada a producción'),
 ('2026-10-13 16:15:00', 6, 10, 100, 'Despachado: contenedor precinto PE845480'),
 ('2026-10-13 17:45:00', 16, 8, 50, 'Estampado/bordado terminado'),
 ('2026-10-13 18:00:00', 10, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-13 22:00:00', 11, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-14 17:00:00', 18, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-10-14 17:30:00', 9, 6, 98, 'Empaque completo: 500 cajas'),
 ('2026-10-15 17:30:00', 20, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-10-15 17:45:00', 12, 4, 70, 'Costura completa'),
 ('2026-10-15 18:30:00', 22, 1, 15, 'Tejido completo: 1100 kg en 44 rollos'),
 ('2026-10-16 08:00:00', 25, 1, 0, 'Orden liberada a producción'),
 ('2026-10-16 18:45:00', 8, 6, 98, 'Empaque completo: 333 cajas'),
 ('2026-10-17 16:00:00', 11, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-17 16:45:00', 9, 10, 100, 'Despachado: contenedor precinto PE368565'),
 ('2026-10-17 17:30:00', 19, 3, 45, 'Corte completo: 125 paquetes habilitados'),
 ('2026-10-17 22:45:00', 10, 6, 98, 'Empaque completo: 400 cajas'),
 ('2026-10-18 16:45:00', 13, 4, 70, 'Costura completa'),
 ('2026-10-18 18:00:00', 23, 1, 15, 'Tejido completo: 2200 kg en 88 rollos'),
 ('2026-10-19 17:30:00', 21, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-10-19 18:15:00', 8, 10, 100, 'Despachado: contenedor precinto PE697515'),
 ('2026-10-19 22:15:00', 15, 4, 70, 'Costura completa'),
 ('2026-10-19 22:30:00', 18, 8, 50, 'Estampado/bordado terminado'),
 ('2026-10-20 08:30:00', 26, 1, 0, 'Orden liberada a producción'),
 ('2026-10-20 16:45:00', 10, 10, 100, 'Despachado: contenedor precinto PE808752'),
 ('2026-10-20 18:30:00', 20, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-10-21 16:15:00', 11, 6, 98, 'Empaque completo: 400 cajas'),
 ('2026-10-21 16:15:00', 12, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-21 16:30:00', 14, 4, 70, 'Costura completa'),
 ('2026-10-21 22:30:00', 24, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-10-22 18:30:00', 22, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-10-23 08:00:00', 27, 1, 0, 'Orden liberada a producción'),
 ('2026-10-24 16:15:00', 11, 10, 100, 'Despachado: contenedor precinto PE269999'),
 ('2026-10-24 16:30:00', 13, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-24 17:45:00', 21, 3, 45, 'Corte completo: 400 paquetes habilitados'),
 ('2026-10-24 22:30:00', 25, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-10-25 16:30:00', 23, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-10-25 17:30:00', 12, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-25 18:00:00', 15, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-26 08:30:00', 28, 1, 0, 'Orden liberada a producción'),
 ('2026-10-26 17:45:00', 17, 4, 70, 'Costura completa'),
 ('2026-10-27 22:15:00', 14, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-27 22:30:00', 22, 3, 45, 'Corte completo: 250 paquetes habilitados'),
 ('2026-10-28 16:15:00', 16, 4, 70, 'Costura completa'),
 ('2026-10-28 16:45:00', 26, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-10-28 17:00:00', 13, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-28 18:45:00', 24, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-10-29 08:00:00', 29, 1, 0, 'Orden liberada a producción'),
 ('2026-10-29 16:00:00', 12, 6, 98, 'Empaque completo: 166 cajas'),
 ('2026-10-29 17:00:00', 15, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-30 08:30:00', 30, 1, 0, 'Orden liberada a producción'),
 ('2026-10-30 18:45:00', 23, 3, 45, 'Corte completo: 500 paquetes habilitados'),
 ('2026-10-31 17:00:00', 27, 1, 15, 'Tejido completo: 2200 kg en 88 rollos'),
 ('2026-10-31 17:45:00', 14, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-31 17:45:00', 25, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-11-01 08:15:00', 31, 1, 0, 'Orden liberada a producción'),
 ('2026-11-01 18:30:00', 22, 8, 50, 'Estampado/bordado terminado'),
 ('2026-11-01 18:45:00', 13, 6, 98, 'Empaque completo: 83 cajas'),
 ('2026-11-01 18:45:00', 19, 4, 70, 'Costura completa'),
 ('2026-11-01 22:00:00', 12, 10, 100, 'Despachado: contenedor precinto PE667436'),
 ('2026-11-01 22:45:00', 17, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-02 18:30:00', 15, 6, 98, 'Empaque completo: 100 cajas'),
 ('2026-11-02 22:30:00', 24, 3, 45, 'Corte completo: 300 paquetes habilitados'),
 ('2026-11-03 18:00:00', 16, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-03 18:15:00', 18, 4, 70, 'Costura completa'),
 ('2026-11-03 18:15:00', 28, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-11-04 17:45:00', 23, 8, 50, 'Estampado/bordado terminado'),
 ('2026-11-04 18:15:00', 13, 10, 100, 'Despachado: contenedor precinto PE688870'),
 ('2026-11-04 18:45:00', 14, 6, 98, 'Empaque completo: 100 cajas'),
 ('2026-11-04 22:30:00', 26, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-11-04 22:45:00', 20, 4, 70, 'Costura completa'),
 ('2026-11-05 08:45:00', 32, 1, 0, 'Orden liberada a producción'),
 ('2026-11-05 16:30:00', 17, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-05 16:45:00', 25, 3, 45, 'Corte completo: 400 paquetes habilitados'),
 ('2026-11-05 17:15:00', 15, 10, 100, 'Despachado: contenedor precinto PE474575'),
 ('2026-11-06 16:45:00', 29, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-11-07 16:00:00', 14, 10, 100, 'Despachado: contenedor precinto PE244662'),
 ('2026-11-07 16:15:00', 27, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-11-07 17:00:00', 24, 8, 50, 'Estampado/bordado terminado'),
 ('2026-11-07 17:45:00', 30, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-11-07 18:00:00', 16, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-07 22:00:00', 19, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-08 08:00:00', 33, 1, 0, 'Orden liberada a producción'),
 ('2026-11-08 22:30:00', 21, 4, 70, 'Costura completa'),
 ('2026-11-09 16:30:00', 31, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-11-09 17:45:00', 26, 3, 45, 'Corte completo: 400 paquetes habilitados'),
 ('2026-11-09 22:00:00', 17, 6, 98, 'Empaque completo: 100 cajas'),
 ('2026-11-09 22:45:00', 18, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-10 16:00:00', 28, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-11-10 22:30:00', 20, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-11 08:15:00', 34, 1, 0, 'Orden liberada a producción'),
 ('2026-11-11 17:45:00', 16, 6, 98, 'Empaque completo: 200 cajas'),
 ('2026-11-11 18:15:00', 19, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-12 08:00:00', 35, 1, 0, 'Orden liberada a producción'),
 ('2026-11-12 17:00:00', 17, 10, 100, 'Despachado: contenedor precinto PE378191'),
 ('2026-11-12 17:15:00', 27, 3, 45, 'Corte completo: 500 paquetes habilitados'),
 ('2026-11-13 16:00:00', 29, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-11-13 17:45:00', 32, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-11-13 22:00:00', 18, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-14 08:30:00', 36, 1, 0, 'Orden liberada a producción'),
 ('2026-11-14 08:30:00', 37, 1, 0, 'Orden liberada a producción'),
 ('2026-11-14 16:15:00', 20, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-14 16:45:00', 16, 10, 100, 'Despachado: contenedor precinto PE232670'),
 ('2026-11-14 17:45:00', 21, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-14 18:15:00', 30, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-11-14 22:30:00', 26, 8, 50, 'Estampado/bordado terminado'),
 ('2026-11-15 08:00:00', 38, 1, 0, 'Orden liberada a producción'),
 ('2026-11-15 16:30:00', 19, 6, 98, 'Empaque completo: 83 cajas'),
 ('2026-11-15 17:45:00', 28, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-11-16 16:15:00', 31, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-11-16 17:15:00', 33, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-11-16 22:00:00', 22, 4, 70, 'Costura completa'),
 ('2026-11-17 08:45:00', 39, 1, 0, 'Orden liberada a producción'),
 ('2026-11-17 18:30:00', 18, 6, 98, 'Empaque completo: 400 cajas'),
 ('2026-11-18 08:15:00', 40, 1, 0, 'Orden liberada a producción'),
 ('2026-11-18 16:15:00', 20, 6, 98, 'Empaque completo: 400 cajas'),
 ('2026-11-18 16:15:00', 29, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-11-18 17:00:00', 19, 10, 100, 'Despachado: contenedor precinto PE811146'),
 ('2026-11-18 22:30:00', 21, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-19 16:00:00', 30, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-11-19 16:15:00', 34, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-11-19 17:45:00', 23, 4, 70, 'Costura completa'),
 ('2026-11-20 16:15:00', 18, 10, 100, 'Despachado: contenedor precinto PE976238'),
 ('2026-11-20 16:15:00', 35, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-11-20 22:00:00', 25, 4, 70, 'Costura completa'),
 ('2026-11-20 22:15:00', 28, 8, 50, 'Estampado/bordado terminado'),
 ('2026-11-20 22:45:00', 32, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-11-21 08:30:00', 41, 1, 0, 'Orden liberada a producción'),
 ('2026-11-21 16:45:00', 20, 10, 100, 'Despachado: contenedor precinto PE442479'),
 ('2026-11-21 18:45:00', 31, 3, 45, 'Corte completo: 400 paquetes habilitados'),
 ('2026-11-22 16:15:00', 21, 6, 98, 'Empaque completo: 266 cajas'),
 ('2026-11-22 16:30:00', 24, 4, 70, 'Costura completa'),
 ('2026-11-22 17:45:00', 36, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-11-22 18:15:00', 37, 1, 15, 'Tejido completo: 990 kg en 40 rollos'),
 ('2026-11-22 22:15:00', 22, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-23 16:45:00', 33, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-11-23 22:30:00', 38, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-11-24 08:15:00', 42, 1, 0, 'Orden liberada a producción'),
 ('2026-11-25 16:45:00', 21, 10, 100, 'Despachado: contenedor precinto PE539915'),
 ('2026-11-25 17:15:00', 32, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-11-25 22:30:00', 39, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-11-25 22:45:00', 23, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-26 17:00:00', 25, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-26 17:30:00', 34, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-11-26 22:00:00', 22, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-26 22:30:00', 40, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-11-27 08:15:00', 43, 1, 0, 'Orden liberada a producción'),
 ('2026-11-27 17:00:00', 27, 4, 70, 'Costura completa'),
 ('2026-11-27 22:45:00', 35, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-11-28 18:45:00', 24, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-28 22:15:00', 33, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-11-29 16:15:00', 37, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-11-29 16:45:00', 41, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-11-29 17:00:00', 23, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-29 17:30:00', 26, 4, 70, 'Costura completa'),
 ('2026-11-29 18:00:00', 36, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-11-30 08:15:00', 44, 1, 0, 'Orden liberada a producción'),
 ('2026-11-30 16:30:00', 25, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-30 17:00:00', 38, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-11-30 18:15:00', 22, 6, 98, 'Empaque completo: 166 cajas'),
 ('2026-12-01 08:00:00', 45, 1, 0, 'Orden liberada a producción'),
 ('2026-12-01 18:15:00', 34, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-12-02 17:15:00', 39, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-12-02 18:30:00', 24, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-12-02 22:30:00', 42, 1, 15, 'Tejido completo: 880 kg en 35 rollos'),
 ('2026-12-02 22:45:00', 35, 3, 45, 'Corte completo: 300 paquetes habilitados'),
 ('2026-12-03 08:30:00', 46, 1, 0, 'Orden liberada a producción'),
 ('2026-12-03 16:30:00', 33, 8, 50, 'Estampado/bordado terminado'),
 ('2026-12-03 17:30:00', 22, 10, 100, 'Despachado: contenedor precinto PE418837'),
 ('2026-12-03 17:30:00', 23, 6, 98, 'Empaque completo: 333 cajas'),
 ('2026-12-03 18:00:00', 40, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-12-03 22:30:00', 27, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-12-03 22:45:00', 29, 4, 70, 'Costura completa'),
 ('2026-12-04 16:00:00', 36, 3, 45, 'Corte completo: 300 paquetes habilitados'),
 ('2026-12-04 16:30:00', 37, 3, 45, 'Corte completo: 225 paquetes habilitados'),
 ('2026-12-04 16:45:00', 30, 4, 70, 'Costura completa'),
 ('2026-12-04 18:00:00', 25, 6, 98, 'Empaque completo: 266 cajas'),
 ('2026-12-05 17:30:00', 43, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-12-05 17:45:00', 40, 3, 40.0, 'Detenido: falta de tela por reproceso de tono'),
 ('2026-12-05 18:00:00', 28, 4, 70, 'Costura completa'),
 ('2026-12-05 22:00:00', 26, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-12-05 22:00:00', 38, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-12-06 16:00:00', 31, 4, 70, 'Costura completa'),
 ('2026-12-06 16:30:00', 41, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-12-06 17:45:00', 23, 10, 100, 'Despachado: contenedor precinto PE549826'),
 ('2026-12-06 22:30:00', 24, 6, 98, 'Empaque completo: 200 cajas'),
 ('2026-12-06 22:30:00', 34, 8, 50, 'Estampado/bordado terminado'),
 ('2026-12-07 16:00:00', 25, 10, 100, 'Despachado: contenedor precinto PE444742'),
 ('2026-12-07 17:30:00', 30, 5, 85.0, 'En planchado y etiquetado'),
 ('2026-12-07 17:45:00', 27, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-12-07 18:15:00', 39, 3, 45, 'Corte completo: 300 paquetes habilitados'),
 ('2026-12-08 17:30:00', 44, 1, 15, 'Tejido completo: 550 kg en 22 rollos'),
 ('2026-12-09 16:45:00', 24, 10, 100, 'Despachado: contenedor precinto PE295634'),
 ('2026-12-09 17:00:00', 35, 4, 62.0, 'Costura de mangas'),
 ('2026-12-09 17:30:00', 45, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-12-09 18:15:00', 26, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-12-09 22:00:00', 29, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-12-09 22:30:00', 36, 8, 50, 'Estampado/bordado terminado'),
 ('2026-12-09 22:45:00', 42, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-12-10 16:00:00', 32, 4, 70, 'Costura completa'),
 ('2026-12-11 16:00:00', 28, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-12-11 16:15:00', 41, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-12-11 16:45:00', 46, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-12-11 17:30:00', 37, 4, 48.0, 'Detenido: remalladora 4 en mantenimiento'),
 ('2026-12-11 18:00:00', 27, 6, 98, 'Empaque completo: 333 cajas'),
 ('2026-12-12 16:00:00', 43, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-12-12 17:15:00', 38, 4, 55.0, 'Costura al 40 %'),
 ('2026-12-12 17:15:00', 45, 2, 20.0, 'En teñido, lote 2 de 4'),
 ('2026-12-12 18:00:00', 31, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-12-13 09:00:00', 47, 1, 5.0, 'Hilado asignado, inicia tejido'),
 ('2026-12-13 11:00:00', 50, 1, 0, 'Programado: inicia tejido el 18/12, hilado reservado'),
 ('2026-12-13 11:15:00', 48, 1, 0, 'Programado: inicia tejido el 15/12, hilado reservado'),
 ('2026-12-13 11:30:00', 49, 1, 0, 'Programado: inicia tejido el 16/12, hilado reservado'),
 ('2026-12-13 16:30:00', 29, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-12-13 17:00:00', 28, 9, 90.25, 'Control de Calidad: 75 % del lote'),
 ('2026-12-13 17:00:00', 34, 4, 60.67, 'Costura: 53 % del lote'),
 ('2026-12-13 17:00:00', 36, 4, 56.67, 'Costura: 33 % del lote'),
 ('2026-12-13 17:15:00', 39, 4, 56.67, 'Costura: 46 % del lote'),
 ('2026-12-13 17:15:00', 41, 8, 48.0, 'Estampado y Bordado: 60 % del lote'),
 ('2026-12-13 17:30:00', 32, 5, 80.0, 'Acabados: 66 % del lote'),
 ('2026-12-13 17:30:00', 43, 3, 36.0, 'Corte: 40 % del lote'),
 ('2026-12-13 17:45:00', 29, 6, 93.5, 'Empaque: 25 % del lote'),
 ('2026-12-13 17:45:00', 31, 9, 88.5, 'Control de Calidad: 50 % del lote'),
 ('2026-12-13 17:45:00', 33, 4, 64.67, 'Costura: 73 % del lote'),
 ('2026-12-13 17:45:00', 44, 2, 27.86, 'Tintorería: 85 % del lote'),
 ('2026-12-13 17:45:00', 46, 2, 21.43, 'Tintorería: 42 % del lote'),
 ('2026-12-13 22:15:00', 26, 6, 98, 'Empaque completo: 266 cajas'),
 ('2026-12-14 07:00:00', 27, 10, 100, 'Despachado: contenedor precinto PE109984'),
 ('2026-12-14 07:00:00', 42, 3, 45, 'Corte completo: 200 paquetes habilitados');

-- Matriz incidencia → responsable (RF03) (50 registros)
INSERT INTO tipo_incidencia (nombre, descripcion, criticidad, id_rol) VALUES
 ('Falla de máquina', 'Máquina detenida o con funcionamiento anormal', 'ALTA', 9),
 ('Diferencia de tono', 'Color fuera del estándar aprobado', 'MEDIA', 2),
 ('Falta de material', 'Insumo o tela no disponible para continuar', 'MEDIA', 7),
 ('Defecto de calidad', 'Prenda o pieza con defecto recurrente', 'MEDIA', 8),
 ('Riesgo de seguridad', 'Condición o acto inseguro en planta', 'CRITICA', 10),
 ('Retraso de pedido', 'Pedido en riesgo de no cumplir la fecha', 'ALTA', 7),
 ('Hilado con título fuera de rango', 'Lote de hilado no cumple el título de la ficha', 'MEDIA', 11),
 ('Hilado húmedo o contaminado', 'Conos con humedad, manchas o fibras extrañas', 'MEDIA', 11),
 ('Diferencia de inventario de hilado', 'Kardex no coincide con el físico', 'BAJA', 11),
 ('Agujeros en tejido', 'Agujeros o carreras repetidas en el rollo', 'MEDIA', 1),
 ('Gramaje fuera de ficha', 'Peso por m² fuera de la tolerancia', 'MEDIA', 1),
 ('Rotura frecuente de hilo', 'El hilo se rompe más de 5 veces por hora', 'BAJA', 15),
 ('Barrado en tejido', 'Franjas visibles por mezcla de lotes', 'ALTA', 1),
 ('Manchas de aceite en tejido', 'Manchas por lubricación de la máquina', 'MEDIA', 41),
 ('Receta no disponible', 'La orden no tiene receta aprobada por laboratorio', 'MEDIA', 40),
 ('Teñido disparejo', 'Variación de tono dentro del mismo lote', 'ALTA', 2),
 ('Encogimiento fuera de rango', 'Encogimiento mayor al 5 % tras rameado', 'MEDIA', 2),
 ('Fuga en máquina de teñido', 'Fuga de agua caliente o vapor en la máquina', 'CRITICA', 9),
 ('Derrame de producto químico', 'Derrame de colorante, álcali o auxiliar', 'CRITICA', 10),
 ('Ancho de tela insuficiente', 'El ancho útil no permite el trazo aprobado', 'MEDIA', 3),
 ('Trazo no aprobado', 'No hay trazo aprobado para la orden', 'MEDIA', 44),
 ('Piezas mal cortadas', 'Piezas fuera de la medida del molde', 'MEDIA', 3),
 ('Cuchilla sin filo', 'Cortadora con cuchilla dañada o sin filo', 'BAJA', 41),
 ('Paquetes incompletos', 'Faltan piezas en el paquete habilitado', 'BAJA', 21),
 ('Estampado agrietado', 'Tinta se agrieta al estirar la prenda', 'MEDIA', 12),
 ('Diseño no aprobado', 'No hay arte aprobado por el cliente', 'MEDIA', 44),
 ('Bordado desalineado', 'Logo fuera de la posición indicada', 'BAJA', 12),
 ('Horno de curado fuera de temperatura', 'El horno no alcanza la temperatura de curado', 'ALTA', 42),
 ('Puntada saltada', 'Costura con puntadas saltadas o flojas', 'MEDIA', 26),
 ('Falta de avíos', 'No hay hilos, etiquetas o cintas para coser', 'MEDIA', 7),
 ('Cuello asimétrico', 'Cuello con caída o asimetría', 'BAJA', 27),
 ('Cuello de botella en línea', 'Una operación acumula paquetes', 'BAJA', 4),
 ('Aguja rota en prenda', 'Fragmento de aguja no ubicado', 'CRITICA', 8),
 ('Medidas fuera de tolerancia', 'Prenda terminada fuera de tabla de medidas', 'MEDIA', 8),
 ('Lote rechazado en AQL', 'El lote supera el número de defectos permitido', 'ALTA', 8),
 ('Etiqueta equivocada', 'Talla o composición no coincide con la prenda', 'MEDIA', 5),
 ('Marca de plancha', 'Brillo o marca por exceso de temperatura', 'BAJA', 29),
 ('Mancha persistente', 'Mancha que no sale con quitamanchas', 'MEDIA', 5),
 ('Caja mal rotulada', 'Rótulo no coincide con el contenido', 'MEDIA', 6),
 ('Falta de cajas o bolsas', 'Material de empaque insuficiente', 'MEDIA', 7),
 ('Packing list con diferencias', 'Cantidades del packing no cuadran', 'ALTA', 13),
 ('Contenedor en mal estado', 'Contenedor húmedo, sucio o con daños', 'ALTA', 46),
 ('Retraso del transportista', 'El camión no llega a la hora programada', 'MEDIA', 46),
 ('Corte de energía', 'Corte eléctrico en una o más áreas', 'ALTA', 42),
 ('Accidente de trabajo', 'Trabajador lesionado durante la jornada', 'CRITICA', 45),
 ('Falta de EPP', 'No hay equipo de protección disponible', 'MEDIA', 10),
 ('Falla del sistema o la app', 'La app o el sistema no responde', 'BAJA', 49),
 ('Consulta de personal', 'Turnos, permisos o asuntos de personal', 'BAJA', 48),
 ('Orden sin programación', 'La orden llegó al área sin estar en el programa semanal', 'MEDIA', 44),
 ('Conato de incendio', 'Fuego controlado o humo en una máquina o tablero', 'CRITICA', 50);

-- Incidencias en orden cronológico: ligadas a pedidos que estaban en esa área ese día; antiguas cerradas, recientes abiertas (50 registros)
INSERT INTO incidencia (registrada_en, id_usuario, id_tipo, id_pedido, descripcion, estado) VALUES
 ('2026-09-16 11:55:00', 5, 44, 14, 'Corte eléctrico en una o más áreas (pedido PED-2026-0074)', 'CERRADA'),
 ('2026-09-18 15:00:00', 8, 3, 13, 'No llega tela del lote L7595 para continuar (pedido PED-2026-0073)', 'CERRADA'),
 ('2026-09-18 17:55:00', 45, 20, 11, 'El ancho útil no permite el trazo aprobado (pedido PED-2026-0071)', 'CERRADA'),
 ('2026-09-20 20:40:00', 10, 25, NULL, 'Tinta se agrieta al estirar la prenda.', 'CERRADA'),
 ('2026-09-21 08:25:00', 12, 4, 6, 'Se repite el mismo defecto en el lote L6831 (pedido PED-2026-0066)', 'CERRADA'),
 ('2026-09-22 17:10:00', 25, 30, 7, 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0067)', 'CERRADA'),
 ('2026-09-23 08:00:00', 14, 38, 4, 'Mancha que no sale con quitamanchas (pedido PED-2026-0064)', 'CERRADA'),
 ('2026-09-24 13:10:00', 39, 3, 5, 'No llega tela del lote L3829 para continuar (pedido PED-2026-0065)', 'CERRADA'),
 ('2026-09-26 19:40:00', 28, 40, 3, 'Material de empaque insuficiente (pedido PED-2026-0063)', 'CERRADA'),
 ('2026-09-27 15:40:00', 29, 44, 2, 'Corte eléctrico en una o más áreas (pedido PED-2026-0062)', 'CERRADA'),
 ('2026-10-01 20:25:00', 30, 7, 18, 'Lote de hilado no cumple el título de la ficha (pedido PED-2026-0078)', 'CERRADA'),
 ('2026-10-10 09:10:00', 21, 24, 17, 'Faltan piezas en el paquete habilitado (pedido PED-2026-0077)', 'CERRADA'),
 ('2026-10-10 11:25:00', 19, 13, 23, 'Franjas visibles por mezcla de lotes (pedido PED-2026-0083)', 'CERRADA'),
 ('2026-10-10 20:10:00', 44, 17, 20, 'Encogimiento mayor al 5 % tras rameado (pedido PED-2026-0080)', 'CERRADA'),
 ('2026-10-13 16:40:00', 34, 4, 16, 'Se repite el mismo defecto en el lote L6058 (pedido PED-2026-0076)', 'CERRADA'),
 ('2026-10-17 20:25:00', 2, 3, 16, 'No llega tela del lote L5491 para continuar (pedido PED-2026-0076)', 'CERRADA'),
 ('2026-10-18 20:40:00', 23, 30, 19, 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0079)', 'CERRADA'),
 ('2026-10-21 21:55:00', 50, 38, 12, 'Mancha que no sale con quitamanchas (pedido PED-2026-0072)', 'CERRADA'),
 ('2026-10-22 13:00:00', 15, 48, NULL, 'Turnos, permisos o asuntos de personal.', 'CERRADA'),
 ('2026-10-23 08:00:00', 28, 39, NULL, 'Rótulo no coincide con el contenido.', 'CERRADA'),
 ('2026-10-25 10:25:00', 18, 9, NULL, 'Kardex no coincide con el físico.', 'CERRADA'),
 ('2026-10-25 10:25:00', 29, 43, NULL, 'El camión no llega a la hora programada.', 'CERRADA'),
 ('2026-10-25 21:10:00', 31, 14, 26, 'Manchas por lubricación de la máquina (pedido PED-2026-0086)', 'CERRADA'),
 ('2026-10-27 15:00:00', 32, 18, 25, 'Fuga de agua caliente o vapor en la máquina (pedido PED-2026-0085)', 'CERRADA'),
 ('2026-10-30 13:00:00', 45, 22, 24, 'Piezas fuera de la medida del molde (pedido PED-2026-0084)', 'CERRADA'),
 ('2026-11-06 13:55:00', 22, 26, 24, 'No hay arte aprobado por el cliente (pedido PED-2026-0084)', 'CERRADA'),
 ('2026-11-07 07:00:00', 49, 29, 25, 'Costura con puntadas saltadas o flojas (pedido PED-2026-0085)', 'CERRADA'),
 ('2026-11-08 07:00:00', 13, 5, 23, 'Cable expuesto cerca de la máquina 21 (pedido PED-2026-0083)', 'CERRADA'),
 ('2026-11-09 16:00:00', 50, 1, 18, 'Máquina 25 se detuvo y no reinicia (pedido PED-2026-0078)', 'CERRADA'),
 ('2026-11-15 14:10:00', 15, 4, 21, 'Se repite el mismo defecto en el lote L3553 (pedido PED-2026-0081)', 'CERRADA'),
 ('2026-11-16 07:10:00', 28, 40, 18, 'Material de empaque insuficiente (pedido PED-2026-0078)', 'CERRADA'),
 ('2026-11-17 14:40:00', 41, 41, 19, 'Cantidades del packing no cuadran (pedido PED-2026-0079)', 'CERRADA'),
 ('2026-11-17 21:40:00', 42, 9, NULL, 'Kardex no coincide con el físico.', 'CERRADA'),
 ('2026-11-20 11:40:00', 5, 4, 35, 'Se repite el mismo defecto en el lote L2722 (pedido PED-2026-0106)', 'CERRADA'),
 ('2026-11-23 07:00:00', 9, 20, 32, 'El ancho útil no permite el trazo aprobado (pedido PED-2026-0091)', 'CERRADA'),
 ('2026-11-23 07:10:00', 20, 17, 35, 'Encogimiento mayor al 5 % tras rameado (pedido PED-2026-0106)', 'CERRADA'),
 ('2026-11-27 07:00:00', 10, 44, NULL, 'Corte eléctrico en una o más áreas.', 'CERRADA'),
 ('2026-12-01 10:20:00', 32, 2, 40, 'Tono fuera de estándar en tela del pedido; se envía a reproceso', 'CERRADA'),
 ('2026-12-02 19:40:00', 37, 33, 29, 'Fragmento de aguja no ubicado (pedido PED-2026-0089)', 'CERRADA'),
 ('2026-12-04 08:10:00', 26, 37, 30, 'Brillo o marca por exceso de temperatura (pedido PED-2026-0104)', 'EN_ATENCION'),
 ('2026-12-04 12:25:00', 23, 30, 32, 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0091)', 'EN_ATENCION'),
 ('2026-12-07 18:00:00', 27, 4, 27, 'Se repite el mismo defecto en el lote L9375 (pedido PED-2026-0087)', 'EN_ATENCION'),
 ('2026-12-09 11:05:00', 9, 3, 40, 'Corte detenido: falta tela del lote en reproceso de tono', 'EN_ATENCION'),
 ('2026-12-10 16:55:00', 41, 42, NULL, 'Contenedor húmedo, sucio o con daños.', 'EN_ATENCION'),
 ('2026-12-10 20:25:00', 28, 40, 27, 'Material de empaque insuficiente (pedido PED-2026-0087)', 'EN_ATENCION'),
 ('2026-12-11 08:10:00', 30, 7, 46, 'Lote de hilado no cumple el título de la ficha (pedido PED-2026-0100)', 'DERIVADA'),
 ('2026-12-11 14:00:00', 7, 13, 46, 'Franjas visibles por mezcla de lotes (pedido PED-2026-0100)', 'DERIVADA'),
 ('2026-12-11 15:40:00', 35, 1, 37, 'Remalladora 4 salta puntada y se detuvo; línea parada', 'EN_ATENCION'),
 ('2026-12-12 12:55:00', 8, 48, NULL, 'Turnos, permisos o asuntos de personal.', 'DERIVADA'),
 ('2026-12-13 09:15:00', 36, 6, 37, 'Pedido detenido por máquina; riesgo para la fecha de entrega', 'DERIVADA');

-- Consultas desde la app en orden cronológico (incluye las que generaron incidencias y las derivadas por falta de información) (100 registros)
INSERT INTO consulta (realizada_en, id_usuario, tipo, texto, respondida, id_procedimiento, id_pedido, id_rol_derivado) VALUES
 ('2026-09-16 11:55:00', 5, 'INCIDENCIA', 'Corte eléctrico en una o más áreas (pedido PED-2026-0074)', TRUE, NULL, 14, 42),
 ('2026-09-18 15:00:00', 8, 'INCIDENCIA', 'No llega tela del lote L7595 para continuar (pedido PED-2026-0073)', TRUE, NULL, 13, 7),
 ('2026-09-18 17:55:00', 45, 'INCIDENCIA', 'El ancho útil no permite el trazo aprobado (pedido PED-2026-0071)', TRUE, NULL, 11, 3),
 ('2026-09-20 20:40:00', 10, 'INCIDENCIA', 'Tinta se agrieta al estirar la prenda.', TRUE, NULL, NULL, 12),
 ('2026-09-21 08:25:00', 12, 'INCIDENCIA', 'Se repite el mismo defecto en el lote L6831 (pedido PED-2026-0066)', TRUE, NULL, 6, 8),
 ('2026-09-22 17:10:00', 25, 'INCIDENCIA', 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0067)', TRUE, NULL, 7, 7),
 ('2026-09-23 08:00:00', 14, 'INCIDENCIA', 'Mancha que no sale con quitamanchas (pedido PED-2026-0064)', TRUE, NULL, 4, 5),
 ('2026-09-24 13:10:00', 39, 'INCIDENCIA', 'No llega tela del lote L3829 para continuar (pedido PED-2026-0065)', TRUE, NULL, 5, 7),
 ('2026-09-26 19:40:00', 28, 'INCIDENCIA', 'Material de empaque insuficiente (pedido PED-2026-0063)', TRUE, NULL, 3, 7),
 ('2026-09-27 15:40:00', 29, 'INCIDENCIA', 'Corte eléctrico en una o más áreas (pedido PED-2026-0062)', TRUE, NULL, 2, 42),
 ('2026-10-01 20:25:00', 30, 'INCIDENCIA', 'Lote de hilado no cumple el título de la ficha (pedido PED-2026-0078)', TRUE, NULL, 18, 11),
 ('2026-10-10 09:10:00', 21, 'INCIDENCIA', 'Faltan piezas en el paquete habilitado (pedido PED-2026-0077)', TRUE, NULL, 17, 21),
 ('2026-10-10 11:25:00', 19, 'INCIDENCIA', 'Franjas visibles por mezcla de lotes (pedido PED-2026-0083)', TRUE, NULL, 23, 1),
 ('2026-10-10 20:10:00', 44, 'INCIDENCIA', 'Encogimiento mayor al 5 % tras rameado (pedido PED-2026-0080)', TRUE, NULL, 20, 2),
 ('2026-10-13 16:40:00', 34, 'INCIDENCIA', 'Se repite el mismo defecto en el lote L6058 (pedido PED-2026-0076)', TRUE, NULL, 16, 8),
 ('2026-10-17 20:25:00', 2, 'INCIDENCIA', 'No llega tela del lote L5491 para continuar (pedido PED-2026-0076)', TRUE, NULL, 16, 7),
 ('2026-10-18 20:40:00', 23, 'INCIDENCIA', 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0079)', TRUE, NULL, 19, 7),
 ('2026-10-21 21:55:00', 50, 'INCIDENCIA', 'Mancha que no sale con quitamanchas (pedido PED-2026-0072)', TRUE, NULL, 12, 5),
 ('2026-10-22 13:00:00', 15, 'INCIDENCIA', 'Turnos, permisos o asuntos de personal.', TRUE, NULL, NULL, 48),
 ('2026-10-23 08:00:00', 28, 'INCIDENCIA', 'Rótulo no coincide con el contenido.', TRUE, NULL, NULL, 6),
 ('2026-10-25 10:25:00', 18, 'INCIDENCIA', 'Kardex no coincide con el físico.', TRUE, NULL, NULL, 11),
 ('2026-10-25 10:25:00', 29, 'INCIDENCIA', 'El camión no llega a la hora programada.', TRUE, NULL, NULL, 46),
 ('2026-10-25 21:10:00', 31, 'INCIDENCIA', 'Manchas por lubricación de la máquina (pedido PED-2026-0086)', TRUE, NULL, 26, 41),
 ('2026-10-27 15:00:00', 32, 'INCIDENCIA', 'Fuga de agua caliente o vapor en la máquina (pedido PED-2026-0085)', TRUE, NULL, 25, 9),
 ('2026-10-30 13:00:00', 45, 'INCIDENCIA', 'Piezas fuera de la medida del molde (pedido PED-2026-0084)', TRUE, NULL, 24, 3),
 ('2026-11-06 13:55:00', 22, 'INCIDENCIA', 'No hay arte aprobado por el cliente (pedido PED-2026-0084)', TRUE, NULL, 24, 44),
 ('2026-11-07 07:00:00', 49, 'INCIDENCIA', 'Costura con puntadas saltadas o flojas (pedido PED-2026-0085)', TRUE, NULL, 25, 26),
 ('2026-11-08 07:00:00', 13, 'INCIDENCIA', 'Cable expuesto cerca de la máquina 21 (pedido PED-2026-0083)', TRUE, NULL, 23, 10),
 ('2026-11-09 16:00:00', 50, 'INCIDENCIA', 'Máquina 25 se detuvo y no reinicia (pedido PED-2026-0078)', TRUE, NULL, 18, 9),
 ('2026-11-11 10:11:00', 3, 'PROCEDIMIENTO', '¿cómo calibro la remalladora?', TRUE, 4, NULL, NULL),
 ('2026-11-11 11:00:00', 22, 'PEDIDO', 'PED-2026-0086', TRUE, NULL, 26, NULL),
 ('2026-11-12 06:10:00', 46, 'PROCEDIMIENTO', '¿cómo hago bordado de logo en máquina computarizada?', TRUE, 26, NULL, NULL),
 ('2026-11-12 22:08:00', 8, 'PROCEDIMIENTO', '¿dónde recojo mi uniforme nuevo?', FALSE, NULL, NULL, 2),
 ('2026-11-13 09:14:00', 4, 'PROCEDIMIENTO', '¿cómo hago reporte de accidente o incidente?', TRUE, 50, NULL, NULL),
 ('2026-11-13 09:34:00', 9, 'PEDIDO', 'PED-2026-0088', TRUE, NULL, 28, NULL),
 ('2026-11-13 19:12:00', 47, 'PROCEDIMIENTO', '¿cómo hago uso de equipos de protección personal?', TRUE, 47, NULL, NULL),
 ('2026-11-14 07:12:00', 15, 'PEDIDO', 'PED-2026-010', FALSE, NULL, NULL, 7),
 ('2026-11-14 12:55:00', 46, 'PROCEDIMIENTO', '¿cómo hago estampado con tinta plastisol?', TRUE, 25, NULL, NULL),
 ('2026-11-15 14:10:00', 15, 'INCIDENCIA', 'Se repite el mismo defecto en el lote L3553 (pedido PED-2026-0081)', TRUE, NULL, 21, 8),
 ('2026-11-16 07:10:00', 28, 'INCIDENCIA', 'Material de empaque insuficiente (pedido PED-2026-0078)', TRUE, NULL, 18, 7),
 ('2026-11-16 11:06:00', 15, 'PEDIDO', 'PED-2026-0081', TRUE, NULL, 21, NULL),
 ('2026-11-16 16:16:00', 19, 'PROCEDIMIENTO', '¿cómo hago control de densidad y gramaje del tejido?', TRUE, 12, NULL, NULL),
 ('2026-11-16 17:53:00', 21, 'PEDIDO', 'PED-2026-0104', TRUE, NULL, 30, NULL),
 ('2026-11-16 18:40:00', 34, 'PROCEDIMIENTO', '¿cómo hago estampado con tinta plastisol?', TRUE, 25, NULL, NULL),
 ('2026-11-17 08:17:00', 21, 'PROCEDIMIENTO', '¿cuándo pagan la gratificación?', FALSE, NULL, NULL, 3),
 ('2026-11-17 11:48:00', 28, 'PROCEDIMIENTO', '¿cómo hago rotulado de cajas de exportación?', TRUE, 40, NULL, NULL),
 ('2026-11-17 14:40:00', 41, 'INCIDENCIA', 'Cantidades del packing no cuadran (pedido PED-2026-0079)', TRUE, NULL, 19, 13),
 ('2026-11-17 20:58:00', 8, 'PEDIDO', 'PED-2026-0092', TRUE, NULL, 33, NULL),
 ('2026-11-17 21:40:00', 42, 'INCIDENCIA', 'Kardex no coincide con el físico.', TRUE, NULL, NULL, 11),
 ('2026-11-17 22:13:00', 12, 'PROCEDIMIENTO', '¿cómo hago control de calidad en línea?', TRUE, 31, NULL, NULL),
 ('2026-11-18 12:34:00', 27, 'PEDIDO', 'PED-2026-9001', FALSE, NULL, NULL, 7),
 ('2026-11-18 14:52:00', 49, 'PROCEDIMIENTO', '¿cómo hago control de calidad en línea?', TRUE, 31, NULL, NULL),
 ('2026-11-18 20:25:00', 8, 'PEDIDO', 'PED-2026-0091', TRUE, NULL, 32, NULL),
 ('2026-11-19 06:47:00', 39, 'PROCEDIMIENTO', '¿cómo hago inspección final por muestreo AQL?', TRUE, 35, NULL, NULL),
 ('2026-11-20 06:23:00', 38, 'PEDIDO', 'PED-2026-0082', TRUE, NULL, 22, NULL),
 ('2026-11-20 11:40:00', 5, 'INCIDENCIA', 'Se repite el mismo defecto en el lote L2722 (pedido PED-2026-0106)', TRUE, NULL, 35, 8),
 ('2026-11-20 22:14:00', 36, 'PROCEDIMIENTO', '¿cómo hago cambio de aguja en máquina recta?', TRUE, 30, NULL, NULL),
 ('2026-11-21 18:37:00', 50, 'PROCEDIMIENTO', '¿cuál es el horario del comedor?', FALSE, NULL, NULL, 5),
 ('2026-11-22 21:33:00', 15, 'PROCEDIMIENTO', '¿cómo hago prueba de encogimiento y revirado?', TRUE, 37, NULL, NULL),
 ('2026-11-22 22:22:00', 27, 'PEDIDO', 'PED-2026-0082', TRUE, NULL, 22, NULL),
 ('2026-11-23 07:00:00', 9, 'INCIDENCIA', 'El ancho útil no permite el trazo aprobado (pedido PED-2026-0091)', TRUE, NULL, 32, 3),
 ('2026-11-23 07:10:00', 20, 'INCIDENCIA', 'Encogimiento mayor al 5 % tras rameado (pedido PED-2026-0106)', TRUE, NULL, 35, 2),
 ('2026-11-23 09:24:00', 11, 'PROCEDIMIENTO', '¿cómo hago uso de equipos de protección personal?', TRUE, 47, NULL, NULL),
 ('2026-11-24 10:21:00', 16, 'PEDIDO', 'PED-2026-010', FALSE, NULL, NULL, 7),
 ('2026-11-24 10:31:00', 46, 'PROCEDIMIENTO', '¿cómo hago estampado con tinta plastisol?', TRUE, 25, NULL, NULL),
 ('2026-11-27 07:00:00', 10, 'INCIDENCIA', 'Corte eléctrico en una o más áreas.', TRUE, NULL, NULL, 42),
 ('2026-11-27 13:15:00', 1, 'PEDIDO', 'PED-2026-0095', TRUE, NULL, 39, NULL),
 ('2026-11-28 10:25:00', 27, 'PROCEDIMIENTO', '¿cómo hago prueba de encogimiento y revirado?', TRUE, 37, NULL, NULL),
 ('2026-11-28 18:55:00', 23, 'PEDIDO', 'PED-2026-0090', TRUE, NULL, 31, NULL),
 ('2026-11-29 09:20:00', 48, 'PROCEDIMIENTO', '¿cómo calibro la remalladora?', TRUE, 4, NULL, NULL),
 ('2026-11-29 10:40:00', 25, 'PROCEDIMIENTO', '¿cuándo pagan la gratificación?', FALSE, NULL, NULL, 4),
 ('2026-11-30 16:02:00', 19, 'PROCEDIMIENTO', '¿cómo hago corrección de agujeros y carreras?', TRUE, 13, NULL, NULL),
 ('2026-12-01 10:20:00', 32, 'INCIDENCIA', 'Tono fuera de estándar en tela del pedido; se envía a reproceso', TRUE, NULL, 40, 2),
 ('2026-12-01 12:16:00', 22, 'PEDIDO', 'PED-2026-0092', TRUE, NULL, 33, NULL),
 ('2026-12-01 17:02:00', 27, 'PROCEDIMIENTO', '¿cómo hago inspección final por muestreo AQL?', TRUE, 35, NULL, NULL),
 ('2026-12-02 06:10:00', 28, 'PEDIDO', 'PED-2026-010', FALSE, NULL, NULL, 7),
 ('2026-12-02 19:40:00', 37, 'INCIDENCIA', 'Fragmento de aguja no ubicado (pedido PED-2026-0089)', TRUE, NULL, 29, 8),
 ('2026-12-03 07:24:00', 46, 'PROCEDIMIENTO', '¿cómo hago estampado con tinta plastisol?', TRUE, 25, NULL, NULL),
 ('2026-12-03 08:26:00', 32, 'PEDIDO', 'PED-2026-0097', TRUE, NULL, 42, NULL),
 ('2026-12-03 09:03:00', 35, 'PROCEDIMIENTO', '¿cómo calibro la remalladora?', TRUE, 4, NULL, NULL),
 ('2026-12-03 19:46:00', 16, 'PEDIDO', 'PED-2026-0083', TRUE, NULL, 23, NULL),
 ('2026-12-04 08:10:00', 26, 'INCIDENCIA', 'Brillo o marca por exceso de temperatura (pedido PED-2026-0104)', TRUE, NULL, 30, 29),
 ('2026-12-04 12:25:00', 23, 'INCIDENCIA', 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0091)', TRUE, NULL, 32, 7),
 ('2026-12-05 07:29:00', 36, 'PROCEDIMIENTO', '¿cómo hago cambio de aguja en máquina recta?', TRUE, 30, NULL, NULL),
 ('2026-12-05 18:38:00', 9, 'PROCEDIMIENTO', '¿cuál es el horario del comedor?', FALSE, NULL, NULL, 3),
 ('2026-12-06 06:49:00', 46, 'PROCEDIMIENTO', '¿cómo hago estampado con tinta plastisol?', TRUE, 25, NULL, NULL),
 ('2026-12-07 18:00:00', 27, 'INCIDENCIA', 'Se repite el mismo defecto en el lote L9375 (pedido PED-2026-0087)', TRUE, NULL, 27, 8),
 ('2026-12-09 06:50:00', 26, 'PEDIDO', 'PED-2026-0090', TRUE, NULL, 31, NULL),
 ('2026-12-09 11:05:00', 9, 'INCIDENCIA', 'Corte detenido: falta tela del lote en reproceso de tono', TRUE, NULL, 40, 7),
 ('2026-12-10 08:41:00', 1, 'PROCEDIMIENTO', '¿a qué temperatura cargo el baño de teñido?', TRUE, 1, NULL, NULL),
 ('2026-12-10 16:55:00', 41, 'INCIDENCIA', 'Contenedor húmedo, sucio o con daños.', TRUE, NULL, NULL, 46),
 ('2026-12-10 20:25:00', 28, 'INCIDENCIA', 'Material de empaque insuficiente (pedido PED-2026-0087)', TRUE, NULL, 27, 7),
 ('2026-12-11 08:10:00', 30, 'INCIDENCIA', 'Lote de hilado no cumple el título de la ficha (pedido PED-2026-0100)', TRUE, NULL, 46, 11),
 ('2026-12-11 08:46:00', 43, 'PEDIDO', 'PED-2026-010', FALSE, NULL, NULL, 7),
 ('2026-12-11 14:00:00', 7, 'INCIDENCIA', 'Franjas visibles por mezcla de lotes (pedido PED-2026-0100)', TRUE, NULL, 46, 1),
 ('2026-12-11 15:40:00', 35, 'INCIDENCIA', 'Remalladora 4 salta puntada y se detuvo; línea parada', TRUE, NULL, 37, 9),
 ('2026-12-12 12:55:00', 8, 'INCIDENCIA', 'Turnos, permisos o asuntos de personal.', TRUE, NULL, NULL, 48),
 ('2026-12-13 09:15:00', 36, 'INCIDENCIA', 'Pedido detenido por máquina; riesgo para la fecha de entrega', TRUE, NULL, 37, 7),
 ('2026-12-13 10:45:00', 39, 'PROCEDIMIENTO', '¿cómo hago inspección final por muestreo AQL?', TRUE, 35, NULL, NULL),
 ('2026-12-13 20:00:00', 7, 'PEDIDO', 'PED-2026-0103', TRUE, NULL, 47, NULL);

-- Ingresos a la app por fotocheck (aceptados y rechazados) (50 registros)
INSERT INTO acceso_app (fecha, id_usuario, codigo_leido, metodo, resultado) VALUES
 ('2026-12-08 06:05:00', 43, 'TDV-000134', 'MANUAL', 'ACEPTADO'),
 ('2026-12-08 06:44:00', 26, 'TDV-000206', 'LECTOR', 'ACEPTADO'),
 ('2026-12-08 06:54:00', 31, 'TDV-000207', 'MANUAL', 'ACEPTADO'),
 ('2026-12-08 07:10:00', 43, 'TDV-000134', 'LECTOR', 'ACEPTADO'),
 ('2026-12-08 07:54:00', 1, 'TDV-000101', 'MANUAL', 'ACEPTADO'),
 ('2026-12-08 14:11:00', 33, 'TDV-000126', 'LECTOR', 'ACEPTADO'),
 ('2026-12-08 14:27:00', 26, 'TDV-000206', 'CAMARA', 'ACEPTADO'),
 ('2026-12-08 14:54:00', NULL, 'TDV-00O1O2', 'CAMARA', 'RECHAZADO'),
 ('2026-12-08 22:09:00', 42, 'TDV-000133', 'CAMARA', 'ACEPTADO'),
 ('2026-12-09 06:18:00', 6, 'TDV-000104', 'CAMARA', 'ACEPTADO'),
 ('2026-12-09 06:27:00', 47, 'TDV-000137', 'MANUAL', 'ACEPTADO'),
 ('2026-12-09 07:04:00', 36, 'TDV-000208', 'LECTOR', 'ACEPTADO'),
 ('2026-12-09 07:13:00', 11, 'TDV-000203', 'LECTOR', 'ACEPTADO'),
 ('2026-12-09 07:46:00', NULL, 'TDV-00O1O2', 'MANUAL', 'RECHAZADO'),
 ('2026-12-09 07:54:00', 19, 'TDV-000115', 'CAMARA', 'ACEPTADO'),
 ('2026-12-09 15:08:00', 44, 'TDV-000135', 'CAMARA', 'ACEPTADO'),
 ('2026-12-09 15:28:00', 41, 'TDV-000209', 'LECTOR', 'ACEPTADO'),
 ('2026-12-09 15:41:00', 41, 'TDV-000209', 'MANUAL', 'ACEPTADO'),
 ('2026-12-10 06:23:00', 45, 'TDV-000136', 'LECTOR', 'ACEPTADO'),
 ('2026-12-10 07:29:00', 6, 'TDV-000104', 'LECTOR', 'ACEPTADO'),
 ('2026-12-10 07:39:00', 12, 'TDV-000109', 'LECTOR', 'ACEPTADO'),
 ('2026-12-10 07:40:00', 50, 'TDV-000140', 'CAMARA', 'ACEPTADO'),
 ('2026-12-10 15:18:00', 11, 'TDV-000203', 'CAMARA', 'ACEPTADO'),
 ('2026-12-10 15:20:00', 33, 'TDV-000126', 'LECTOR', 'ACEPTADO'),
 ('2026-12-10 22:12:00', 8, 'TDV-000106', 'LECTOR', 'ACEPTADO'),
 ('2026-12-10 22:17:00', 50, 'TDV-000140', 'MANUAL', 'ACEPTADO'),
 ('2026-12-10 22:26:00', 39, 'TDV-000131', 'LECTOR', 'ACEPTADO'),
 ('2026-12-11 06:18:00', 25, 'TDV-000120', 'CAMARA', 'ACEPTADO'),
 ('2026-12-11 07:18:00', 21, 'TDV-000205', 'LECTOR', 'ACEPTADO'),
 ('2026-12-11 14:20:00', 1, 'TDV-000101', 'LECTOR', 'ACEPTADO'),
 ('2026-12-11 14:47:00', 3, 'TDV-000201', 'LECTOR', 'ACEPTADO'),
 ('2026-12-11 14:53:00', 43, 'TDV-000134', 'CAMARA', 'ACEPTADO'),
 ('2026-12-11 15:02:00', 38, 'TDV-000130', 'MANUAL', 'ACEPTADO'),
 ('2026-12-11 15:06:00', 33, 'TDV-000126', 'MANUAL', 'ACEPTADO'),
 ('2026-12-11 15:40:00', 18, 'TDV-000114', 'CAMARA', 'ACEPTADO'),
 ('2026-12-11 15:55:00', NULL, 'TDV-999999', 'MANUAL', 'RECHAZADO'),
 ('2026-12-12 06:03:00', 8, 'TDV-000106', 'CAMARA', 'ACEPTADO'),
 ('2026-12-12 06:07:00', 14, 'TDV-000111', 'LECTOR', 'ACEPTADO'),
 ('2026-12-12 06:16:00', 46, 'TDV-000210', 'LECTOR', 'ACEPTADO'),
 ('2026-12-12 06:51:00', 25, 'TDV-000120', 'MANUAL', 'ACEPTADO'),
 ('2026-12-12 06:57:00', 19, 'TDV-000115', 'LECTOR', 'ACEPTADO'),
 ('2026-12-12 14:16:00', 20, 'TDV-000116', 'MANUAL', 'ACEPTADO'),
 ('2026-12-12 22:26:00', 5, 'TDV-000103', 'LECTOR', 'ACEPTADO'),
 ('2026-12-12 22:45:00', 13, 'TDV-000110', 'MANUAL', 'ACEPTADO'),
 ('2026-12-12 22:46:00', NULL, 'TDV-999999', 'MANUAL', 'RECHAZADO'),
 ('2026-12-13 06:03:00', 45, 'TDV-000136', 'LECTOR', 'ACEPTADO'),
 ('2026-12-13 06:23:00', 7, 'TDV-000105', 'CAMARA', 'ACEPTADO'),
 ('2026-12-13 14:18:00', 38, 'TDV-000130', 'LECTOR', 'ACEPTADO'),
 ('2026-12-13 15:22:00', 50, 'TDV-000140', 'LECTOR', 'ACEPTADO'),
 ('2026-12-13 22:40:00', 43, 'TDV-000134', 'LECTOR', 'ACEPTADO');

-- =====================================================================
-- NOTA MariaDB: bloqueo por intentos fallidos (equivale a FAILED_LOGIN_ATTEMPTS)
--  En XAMPP > MySQL > Config > my.ini, sección [mysqld], agregar:
--      max_password_errors = 5
--  Al llegar a 5 errores la cuenta queda bloqueada hasta que root ejecute
--  FLUSH PRIVILEGES. No se aplica aquí porque afecta a TODAS las cuentas.
-- =====================================================================


-- #####################################################################
-- PARTE 1.2 · Login Spring Boot (fotocheck + contraseña)
-- #####################################################################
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


-- #####################################################################
-- PARTE 1.3 · Arreglo XAMPP para svc_springboot
-- #####################################################################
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


-- #####################################################################
-- PARTE 2 · tdv_connect (archivo TDV_Connect_Base_Definitiva, adaptado a MariaDB:
--   la huella SHA-256 usa CAST(... AS CHAR) para que la verificación dé INTEGRA)
-- #####################################################################
-- TDV CONNECT | Base de datos del prototipo web | MySQL 8.0.16+
-- NUEVA instalación: ejecutar una sola vez. No elimina asistente_textil ni ninguna otra BD.
-- Detener en el primer error (Workbench: desactivar continuar tras error).
-- Si tdv_connect ya existe, detener la ejecución. No ejecutar sobre una instalación existente.
-- Datos ficticios. Credenciales de aplicación solo para pruebas; cambiar antes de publicar.
SET NAMES utf8mb4;
SET @tdv_actor_id=NULL;
DROP DATABASE IF EXISTS tdv_connect;   -- reinstalación limpia en phpMyAdmin
CREATE DATABASE tdv_connect CHARACTER SET utf8mb4 COLLATE utf8mb4_spanish_ci;
USE tdv_connect;


CREATE TABLE area (
  id_area      TINYINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  nombre       VARCHAR(40) NOT NULL UNIQUE,          -- Tejeduría, Tintorería, ...
  es_productiva BOOLEAN NOT NULL DEFAULT TRUE,
  orden_proceso TINYINT UNSIGNED NOT NULL UNIQUE      -- secuencia en la planta
) ENGINE=InnoDB;

CREATE TABLE rol_responsable (                        -- matriz de responsables (RF03)
  id_rol       SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  nombre       VARCHAR(60) NOT NULL UNIQUE,           -- "Jefe de Tintorería"
  id_area      TINYINT UNSIGNED NULL,
  es_jefe_area BOOLEAN NOT NULL DEFAULT FALSE,
  contacto     VARCHAR(100) NOT NULL,                 -- anexo / correo del puesto
  CONSTRAINT fk_rol_area FOREIGN KEY (id_area) REFERENCES area(id_area)
) ENGINE=InnoDB;

CREATE TABLE usuario_app (                            -- operarios y supervisores (formularios)
  id_usuario   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  codigo_fotocheck VARCHAR(20) NOT NULL UNIQUE,       -- código de barras del fotocheck (TDV-NNNNNN)
  email        VARCHAR(120) NULL UNIQUE,              -- opcional: no todo operario tiene correo
  nombre       VARCHAR(100) NOT NULL,
  perfil       ENUM('OPERARIO','SUPERVISOR','PLANEAMIENTO','ADMINISTRADOR') NOT NULL,
  id_area      TINYINT UNSIGNED NULL,
  activo       BOOLEAN NOT NULL DEFAULT TRUE,
  creado_en    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_usr_area FOREIGN KEY (id_area) REFERENCES area(id_area),
  admin_unico TINYINT GENERATED ALWAYS AS (CASE WHEN perfil='ADMINISTRADOR' THEN 1 ELSE NULL END) STORED,
  UNIQUE KEY uq_admin_unico (admin_unico),
  CONSTRAINT ck_usr_fotocheck CHECK (codigo_fotocheck REGEXP '^TDV-[0-9]{6}$'),
  CONSTRAINT ck_admin_activo CHECK (perfil<>'ADMINISTRADOR' OR activo=TRUE),
  CONSTRAINT ck_usr_area CHECK ((perfil='ADMINISTRADOR' AND id_area IS NULL) OR (perfil<>'ADMINISTRADOR' AND id_area IS NOT NULL))
) ENGINE=InnoDB;

CREATE TABLE acceso_app (
  id_acceso    BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  id_usuario   INT UNSIGNED NULL,                     -- NULL si el código no existe
  codigo_leido VARCHAR(40) NOT NULL,
  metodo       ENUM('CAMARA','LECTOR','MANUAL') NOT NULL,
  resultado    ENUM('ACEPTADO','RECHAZADO') NOT NULL,
  fecha        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_acc_usr FOREIGN KEY (id_usuario) REFERENCES usuario_app(id_usuario),
  KEY ix_acc_fecha (fecha)
) ENGINE=InnoDB;

CREATE TABLE fuente_documento (
  id_fuente    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  titulo       VARCHAR(150) NOT NULL,
  tipo         ENUM('INSTRUCTIVO','MANUAL','FICHA_TECNICA','POLITICA','SISTEMA') NOT NULL,
  version      VARCHAR(10) NOT NULL,
  fecha_publicacion DATE NOT NULL,
  ubicacion    VARCHAR(255) NULL,                     -- ruta o URL del documento
  UNIQUE KEY uq_fuente_version (titulo, version)
) ENGINE=InnoDB;

CREATE TABLE procedimiento (
  id_procedimiento INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  codigo       VARCHAR(20) NOT NULL UNIQUE,           -- PRO-TIN-001
  titulo       VARCHAR(150) NOT NULL,
  id_area      TINYINT UNSIGNED NOT NULL,
  contenido    TEXT NOT NULL,
  palabras_clave VARCHAR(255) NOT NULL,
  id_fuente    INT UNSIGNED NOT NULL,
  version      VARCHAR(10) NOT NULL,
  fecha_vigencia DATE NOT NULL,
  estado       ENUM('VIGENTE','OBSOLETO') NOT NULL DEFAULT 'VIGENTE',
  CONSTRAINT fk_proc_area   FOREIGN KEY (id_area)   REFERENCES area(id_area),
  CONSTRAINT fk_proc_fuente FOREIGN KEY (id_fuente) REFERENCES fuente_documento(id_fuente),
  FULLTEXT KEY ft_proc (titulo, contenido, palabras_clave)   -- búsqueda en lenguaje natural
) ENGINE=InnoDB;

CREATE TABLE pedido (
  id_pedido    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  codigo       VARCHAR(20) NOT NULL UNIQUE,           -- PED-2026-0001
  cliente      VARCHAR(100) NOT NULL,
  prenda       VARCHAR(100) NOT NULL,
  cantidad     INT UNSIGNED NOT NULL,
  fecha_entrega DATE NOT NULL,
  id_area_actual TINYINT UNSIGNED NOT NULL,           -- ubicación actual
  avance_pct   DECIMAL(5,2) NOT NULL DEFAULT 0,
  estado       ENUM('PROGRAMADO','EN_PROCESO','DETENIDO','TERMINADO','DESPACHADO') NOT NULL DEFAULT 'PROGRAMADO',
  prioridad ENUM('NORMAL','ALTA','URGENTE') NOT NULL DEFAULT 'NORMAL',
  fecha_inicio_programada DATE NULL,
  modo_seguimiento ENUM('AREA','SUBETAPA') NOT NULL DEFAULT 'AREA',
  creado_por INT UNSIGNED NULL,
  id_fuente    INT UNSIGNED NOT NULL,                 -- sistema de donde proviene el dato
  actualizado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_ped_creador FOREIGN KEY (creado_por) REFERENCES usuario_app(id_usuario),
  CONSTRAINT fk_ped_area   FOREIGN KEY (id_area_actual) REFERENCES area(id_area),
  CONSTRAINT fk_ped_fuente FOREIGN KEY (id_fuente) REFERENCES fuente_documento(id_fuente),
  CONSTRAINT ck_ped_avance CHECK (avance_pct BETWEEN 0 AND 100),
  CONSTRAINT ck_ped_cant   CHECK (cantidad > 0)
) ENGINE=InnoDB;

CREATE TABLE pedido_avance (                          -- historial de avance por área
  id_avance    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  id_pedido    INT UNSIGNED NOT NULL,
  id_area      TINYINT UNSIGNED NOT NULL,
  avance_pct   DECIMAL(5,2) NOT NULL,
  id_usuario INT UNSIGNED NULL,
  observacion  VARCHAR(255) NULL,
  registrado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_av_usuario FOREIGN KEY (id_usuario) REFERENCES usuario_app(id_usuario),
  CONSTRAINT fk_av_pedido FOREIGN KEY (id_pedido) REFERENCES pedido(id_pedido),
  CONSTRAINT fk_av_area   FOREIGN KEY (id_area)   REFERENCES area(id_area),
  CONSTRAINT ck_av_pct CHECK (avance_pct BETWEEN 0 AND 100)
) ENGINE=InnoDB;

CREATE TABLE tipo_incidencia (                        -- matriz incidencia -> responsable
  id_tipo      SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  nombre       VARCHAR(80) NOT NULL UNIQUE,
  descripcion  VARCHAR(255) NOT NULL,
  criticidad   ENUM('BAJA','MEDIA','ALTA','CRITICA') NOT NULL,
  id_rol       SMALLINT UNSIGNED NOT NULL,
  CONSTRAINT fk_tipo_rol FOREIGN KEY (id_rol) REFERENCES rol_responsable(id_rol)
) ENGINE=InnoDB;

CREATE TABLE incidencia (
  id_incidencia INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  id_usuario   INT UNSIGNED NOT NULL,
  id_tipo      SMALLINT UNSIGNED NOT NULL,
  id_pedido    INT UNSIGNED NULL,
  descripcion  VARCHAR(500) NOT NULL,
  estado       ENUM('REGISTRADA','DERIVADA','EN_ATENCION','CERRADA') NOT NULL DEFAULT 'DERIVADA',
  registrada_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  atendido_por INT UNSIGNED NULL,
  resolucion VARCHAR(500) NULL,
  cerrada_en DATETIME NULL,
  FOREIGN KEY (atendido_por) REFERENCES usuario_app(id_usuario),
  CONSTRAINT fk_inc_usr    FOREIGN KEY (id_usuario) REFERENCES usuario_app(id_usuario),
  CONSTRAINT fk_inc_tipo   FOREIGN KEY (id_tipo)    REFERENCES tipo_incidencia(id_tipo),
  CONSTRAINT fk_inc_pedido FOREIGN KEY (id_pedido)  REFERENCES pedido(id_pedido)
) ENGINE=InnoDB;

CREATE TABLE consulta (                               -- bitácora de preguntas del formulario
  id_consulta  BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  id_usuario   INT UNSIGNED NOT NULL,
  tipo         ENUM('PROCEDIMIENTO','PEDIDO','INCIDENCIA') NOT NULL,
  texto        VARCHAR(500) NOT NULL,
  respondida   BOOLEAN NOT NULL,                      -- FALSE = sin respuesta (RF05)
  id_procedimiento INT UNSIGNED NULL,
  id_pedido    INT UNSIGNED NULL,
  id_rol_derivado SMALLINT UNSIGNED NULL,             -- a quién se orientó
  realizada_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_con_usr  FOREIGN KEY (id_usuario)       REFERENCES usuario_app(id_usuario),
  CONSTRAINT fk_con_proc FOREIGN KEY (id_procedimiento) REFERENCES procedimiento(id_procedimiento),
  CONSTRAINT fk_con_ped  FOREIGN KEY (id_pedido)        REFERENCES pedido(id_pedido),
  CONSTRAINT fk_con_rol  FOREIGN KEY (id_rol_derivado)  REFERENCES rol_responsable(id_rol)
) ENGINE=InnoDB;


-- Credenciales separadas del perfil; hash scrypt, nunca contraseña en claro.
CREATE TABLE credencial_app (
 id_usuario INT UNSIGNED PRIMARY KEY,
 salt CHAR(32) NOT NULL,
 hash_clave CHAR(128) NOT NULL,
 intentos_fallidos SMALLINT UNSIGNED NOT NULL DEFAULT 0,
 bloqueado_hasta DATETIME NULL,
 cambiar_clave BOOLEAN NOT NULL DEFAULT TRUE,
 actualizado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
 FOREIGN KEY (id_usuario) REFERENCES usuario_app(id_usuario)
) ENGINE=InnoDB;
CREATE TABLE sesion_app (
 token_hash CHAR(64) PRIMARY KEY,
 id_usuario INT UNSIGNED NOT NULL,
 creada_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 expira_en DATETIME NOT NULL,
 revocada_en DATETIME NULL,
 FOREIGN KEY (id_usuario) REFERENCES usuario_app(id_usuario),
 KEY ix_sesion_usuario(id_usuario,expira_en)
) ENGINE=InnoDB;
CREATE TABLE subetapa (
 id_subetapa SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 id_area TINYINT UNSIGNED NOT NULL,
 nombre VARCHAR(100) NOT NULL,
 orden TINYINT UNSIGNED NOT NULL,
 activa BOOLEAN NOT NULL DEFAULT TRUE,
 UNIQUE KEY uq_sub_orden(id_area,orden),
 UNIQUE KEY uq_sub_nombre(id_area,nombre),
 FOREIGN KEY (id_area) REFERENCES area(id_area)
) ENGINE=InnoDB;
-- Capacitación/habilitación; no confundir con la asignación a un pedido.
CREATE TABLE usuario_subetapa (
 id_usuario INT UNSIGNED NOT NULL,
 id_subetapa SMALLINT UNSIGNED NOT NULL,
 habilitado BOOLEAN NOT NULL DEFAULT TRUE,
 PRIMARY KEY (id_usuario,id_subetapa),
 FOREIGN KEY (id_usuario) REFERENCES usuario_app(id_usuario),
 FOREIGN KEY (id_subetapa) REFERENCES subetapa(id_subetapa)
) ENGINE=InnoDB;
-- Ruta propia de cada pedido: puede excluir estampado si no aplica.
CREATE TABLE pedido_subetapa (
 id_pedido_subetapa BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 id_pedido INT UNSIGNED NOT NULL,
 id_subetapa SMALLINT UNSIGNED NOT NULL,
 secuencia SMALLINT UNSIGNED NOT NULL,
 estado ENUM('PENDIENTE','EN_PROCESO','POR_VALIDAR','VALIDADA') NOT NULL DEFAULT 'PENDIENTE',
 iniciada_en DATETIME NULL,
 validada_en DATETIME NULL,
 validada_por INT UNSIGNED NULL,
 UNIQUE KEY uq_ruta_sec(id_pedido,secuencia),
 UNIQUE KEY uq_ruta_sub(id_pedido,id_subetapa),
 FOREIGN KEY (id_pedido) REFERENCES pedido(id_pedido),
 FOREIGN KEY (id_subetapa) REFERENCES subetapa(id_subetapa),
 FOREIGN KEY (validada_por) REFERENCES usuario_app(id_usuario)
) ENGINE=InnoDB;
-- N trabajadores por tarea y N tareas por trabajador.
CREATE TABLE asignacion_pedido (
 id_asignacion BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 id_pedido_subetapa BIGINT UNSIGNED NOT NULL,
 id_operario INT UNSIGNED NOT NULL,
 asignado_por INT UNSIGNED NOT NULL,
 estado ENUM('ASIGNADA','ENVIADA','VALIDADA','RECHAZADA','CANCELADA') NOT NULL DEFAULT 'ASIGNADA',
 asignada_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 enviada_en DATETIME NULL,
 observacion VARCHAR(500) NULL,
 UNIQUE KEY uq_asignacion(id_pedido_subetapa,id_operario),
 FOREIGN KEY (id_pedido_subetapa) REFERENCES pedido_subetapa(id_pedido_subetapa),
 FOREIGN KEY (id_operario) REFERENCES usuario_app(id_usuario),
 FOREIGN KEY (asignado_por) REFERENCES usuario_app(id_usuario)
) ENGINE=InnoDB;
CREATE TABLE validacion_subetapa (
 id_validacion BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 id_pedido_subetapa BIGINT UNSIGNED NOT NULL,
 id_supervisor INT UNSIGNED NOT NULL,
 decision ENUM('APROBADA','RECHAZADA') NOT NULL,
 observacion VARCHAR(500) NOT NULL,
 fecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 FOREIGN KEY (id_pedido_subetapa) REFERENCES pedido_subetapa(id_pedido_subetapa),
 FOREIGN KEY (id_supervisor) REFERENCES usuario_app(id_usuario)
) ENGINE=InnoDB;
CREATE TABLE notificacion (
 id_notificacion BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 id_usuario INT UNSIGNED NOT NULL,
 id_pedido INT UNSIGNED NULL,
 mensaje VARCHAR(255) NOT NULL,
 creada_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 leida_en DATETIME NULL,
 FOREIGN KEY (id_usuario) REFERENCES usuario_app(id_usuario),
 FOREIGN KEY (id_pedido) REFERENCES pedido(id_pedido)
) ENGINE=InnoDB;
CREATE TABLE auditoria (
 id_auditoria BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 tabla VARCHAR(40) NOT NULL,
 operacion ENUM('INSERT','UPDATE','DELETE') NOT NULL,
 id_registro VARCHAR(100) NOT NULL,
 datos_antes JSON NULL,
 datos_despues JSON NULL,
 usuario_bd VARCHAR(100) NOT NULL,
 id_usuario_app INT UNSIGNED NULL,
 fecha DATETIME(6) NOT NULL,
 hash_anterior CHAR(64) NULL,
 hash_actual CHAR(64) NOT NULL,
 KEY ix_audit_tabla(tabla,id_registro), KEY ix_audit_fecha(fecha)
) ENGINE=InnoDB;
CREATE TABLE auditoria_cabeza (id TINYINT PRIMARY KEY, ultimo_hash CHAR(64) NULL) ENGINE=InnoDB;
INSERT INTO auditoria_cabeza VALUES (1,NULL);
DELIMITER $$
CREATE PROCEDURE sp_auditar(IN p_tabla VARCHAR(40), IN p_op VARCHAR(6), IN p_id VARCHAR(100), IN p_antes JSON, IN p_despues JSON)
BEGIN
 DECLARE v_prev CHAR(64); DECLARE v_hash CHAR(64); DECLARE v_fecha DATETIME(6) DEFAULT NOW(6); DECLARE v_actor INT UNSIGNED;
 SET v_actor=@tdv_actor_id;
 SELECT ultimo_hash INTO v_prev FROM auditoria_cabeza WHERE id=1 FOR UPDATE;
 SET v_hash=SHA2(CAST(JSON_ARRAY(v_prev,p_tabla,p_op,p_id,CAST(p_antes AS CHAR),CAST(p_despues AS CHAR),USER(),CAST(v_actor AS CHAR),DATE_FORMAT(v_fecha,'%Y-%m-%d %H:%i:%s.%f')) AS CHAR),256);
 INSERT INTO auditoria(tabla,operacion,id_registro,datos_antes,datos_despues,usuario_bd,id_usuario_app,fecha,hash_anterior,hash_actual)
 VALUES(p_tabla,p_op,p_id,p_antes,p_despues,USER(),v_actor,v_fecha,v_prev,v_hash);
 UPDATE auditoria_cabeza SET ultimo_hash=v_hash WHERE id=1;
END$$
CREATE TRIGGER trg_admin_proteger_upd BEFORE UPDATE ON usuario_app FOR EACH ROW
BEGIN
 IF OLD.perfil='ADMINISTRADOR' AND (NEW.perfil<>'ADMINISTRADOR' OR NOT NEW.activo) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se puede desactivar o cambiar el perfil del único administrador'; END IF;
END$$
CREATE TRIGGER trg_admin_proteger_del BEFORE DELETE ON usuario_app FOR EACH ROW
BEGIN
 IF OLD.perfil='ADMINISTRADOR' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se puede eliminar el único administrador'; END IF;
END$$
CREATE TRIGGER trg_auditoria_no_update BEFORE UPDATE ON auditoria FOR EACH ROW
 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Auditoría de solo inserción'$$
CREATE TRIGGER trg_auditoria_no_delete BEFORE DELETE ON auditoria FOR EACH ROW
 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Auditoría de solo inserción'$$
DELIMITER ;


DELIMITER $$

CREATE TRIGGER trg_area_ins AFTER INSERT ON area FOR EACH ROW
 CALL sp_auditar('area','INSERT',CAST(NEW.id_area AS CHAR),NULL,JSON_OBJECT('id_area',NEW.id_area,'nombre',NEW.nombre,'orden_proceso',NEW.orden_proceso,'es_productiva',NEW.es_productiva))$$

CREATE TRIGGER trg_area_upd AFTER UPDATE ON area FOR EACH ROW
 CALL sp_auditar('area','UPDATE',CAST(NEW.id_area AS CHAR),JSON_OBJECT('id_area',OLD.id_area,'nombre',OLD.nombre,'orden_proceso',OLD.orden_proceso,'es_productiva',OLD.es_productiva),JSON_OBJECT('id_area',NEW.id_area,'nombre',NEW.nombre,'orden_proceso',NEW.orden_proceso,'es_productiva',NEW.es_productiva))$$

CREATE TRIGGER trg_area_del AFTER DELETE ON area FOR EACH ROW
 CALL sp_auditar('area','DELETE',CAST(OLD.id_area AS CHAR),JSON_OBJECT('id_area',OLD.id_area,'nombre',OLD.nombre,'orden_proceso',OLD.orden_proceso,'es_productiva',OLD.es_productiva),NULL)$$

CREATE TRIGGER trg_rol_responsable_ins AFTER INSERT ON rol_responsable FOR EACH ROW
 CALL sp_auditar('rol_responsable','INSERT',CAST(NEW.id_rol AS CHAR),NULL,JSON_OBJECT('id_rol',NEW.id_rol,'nombre',NEW.nombre,'id_area',NEW.id_area,'es_jefe_area',NEW.es_jefe_area,'contacto',NEW.contacto))$$

CREATE TRIGGER trg_rol_responsable_upd AFTER UPDATE ON rol_responsable FOR EACH ROW
 CALL sp_auditar('rol_responsable','UPDATE',CAST(NEW.id_rol AS CHAR),JSON_OBJECT('id_rol',OLD.id_rol,'nombre',OLD.nombre,'id_area',OLD.id_area,'es_jefe_area',OLD.es_jefe_area,'contacto',OLD.contacto),JSON_OBJECT('id_rol',NEW.id_rol,'nombre',NEW.nombre,'id_area',NEW.id_area,'es_jefe_area',NEW.es_jefe_area,'contacto',NEW.contacto))$$

CREATE TRIGGER trg_rol_responsable_del AFTER DELETE ON rol_responsable FOR EACH ROW
 CALL sp_auditar('rol_responsable','DELETE',CAST(OLD.id_rol AS CHAR),JSON_OBJECT('id_rol',OLD.id_rol,'nombre',OLD.nombre,'id_area',OLD.id_area,'es_jefe_area',OLD.es_jefe_area,'contacto',OLD.contacto),NULL)$$

CREATE TRIGGER trg_usuario_app_ins AFTER INSERT ON usuario_app FOR EACH ROW
 CALL sp_auditar('usuario_app','INSERT',CAST(NEW.id_usuario AS CHAR),NULL,JSON_OBJECT('id_usuario',NEW.id_usuario,'codigo_fotocheck',NEW.codigo_fotocheck,'email',NEW.email,'nombre',NEW.nombre,'perfil',NEW.perfil,'id_area',NEW.id_area,'activo',NEW.activo))$$

CREATE TRIGGER trg_usuario_app_upd AFTER UPDATE ON usuario_app FOR EACH ROW
 CALL sp_auditar('usuario_app','UPDATE',CAST(NEW.id_usuario AS CHAR),JSON_OBJECT('id_usuario',OLD.id_usuario,'codigo_fotocheck',OLD.codigo_fotocheck,'email',OLD.email,'nombre',OLD.nombre,'perfil',OLD.perfil,'id_area',OLD.id_area,'activo',OLD.activo),JSON_OBJECT('id_usuario',NEW.id_usuario,'codigo_fotocheck',NEW.codigo_fotocheck,'email',NEW.email,'nombre',NEW.nombre,'perfil',NEW.perfil,'id_area',NEW.id_area,'activo',NEW.activo))$$

CREATE TRIGGER trg_usuario_app_del AFTER DELETE ON usuario_app FOR EACH ROW
 CALL sp_auditar('usuario_app','DELETE',CAST(OLD.id_usuario AS CHAR),JSON_OBJECT('id_usuario',OLD.id_usuario,'codigo_fotocheck',OLD.codigo_fotocheck,'email',OLD.email,'nombre',OLD.nombre,'perfil',OLD.perfil,'id_area',OLD.id_area,'activo',OLD.activo),NULL)$$

CREATE TRIGGER trg_acceso_app_ins AFTER INSERT ON acceso_app FOR EACH ROW
 CALL sp_auditar('acceso_app','INSERT',CAST(NEW.id_acceso AS CHAR),NULL,JSON_OBJECT('id_acceso',NEW.id_acceso,'id_usuario',NEW.id_usuario,'codigo_leido',NEW.codigo_leido,'metodo',NEW.metodo,'resultado',NEW.resultado,'fecha',NEW.fecha))$$

CREATE TRIGGER trg_acceso_app_upd AFTER UPDATE ON acceso_app FOR EACH ROW
 CALL sp_auditar('acceso_app','UPDATE',CAST(NEW.id_acceso AS CHAR),JSON_OBJECT('id_acceso',OLD.id_acceso,'id_usuario',OLD.id_usuario,'codigo_leido',OLD.codigo_leido,'metodo',OLD.metodo,'resultado',OLD.resultado,'fecha',OLD.fecha),JSON_OBJECT('id_acceso',NEW.id_acceso,'id_usuario',NEW.id_usuario,'codigo_leido',NEW.codigo_leido,'metodo',NEW.metodo,'resultado',NEW.resultado,'fecha',NEW.fecha))$$

CREATE TRIGGER trg_acceso_app_del AFTER DELETE ON acceso_app FOR EACH ROW
 CALL sp_auditar('acceso_app','DELETE',CAST(OLD.id_acceso AS CHAR),JSON_OBJECT('id_acceso',OLD.id_acceso,'id_usuario',OLD.id_usuario,'codigo_leido',OLD.codigo_leido,'metodo',OLD.metodo,'resultado',OLD.resultado,'fecha',OLD.fecha),NULL)$$

CREATE TRIGGER trg_fuente_documento_ins AFTER INSERT ON fuente_documento FOR EACH ROW
 CALL sp_auditar('fuente_documento','INSERT',CAST(NEW.id_fuente AS CHAR),NULL,JSON_OBJECT('id_fuente',NEW.id_fuente,'titulo',NEW.titulo,'tipo',NEW.tipo,'version',NEW.version,'fecha_publicacion',NEW.fecha_publicacion,'ubicacion',NEW.ubicacion))$$

CREATE TRIGGER trg_fuente_documento_upd AFTER UPDATE ON fuente_documento FOR EACH ROW
 CALL sp_auditar('fuente_documento','UPDATE',CAST(NEW.id_fuente AS CHAR),JSON_OBJECT('id_fuente',OLD.id_fuente,'titulo',OLD.titulo,'tipo',OLD.tipo,'version',OLD.version,'fecha_publicacion',OLD.fecha_publicacion,'ubicacion',OLD.ubicacion),JSON_OBJECT('id_fuente',NEW.id_fuente,'titulo',NEW.titulo,'tipo',NEW.tipo,'version',NEW.version,'fecha_publicacion',NEW.fecha_publicacion,'ubicacion',NEW.ubicacion))$$

CREATE TRIGGER trg_fuente_documento_del AFTER DELETE ON fuente_documento FOR EACH ROW
 CALL sp_auditar('fuente_documento','DELETE',CAST(OLD.id_fuente AS CHAR),JSON_OBJECT('id_fuente',OLD.id_fuente,'titulo',OLD.titulo,'tipo',OLD.tipo,'version',OLD.version,'fecha_publicacion',OLD.fecha_publicacion,'ubicacion',OLD.ubicacion),NULL)$$

CREATE TRIGGER trg_procedimiento_ins AFTER INSERT ON procedimiento FOR EACH ROW
 CALL sp_auditar('procedimiento','INSERT',CAST(NEW.id_procedimiento AS CHAR),NULL,JSON_OBJECT('id_procedimiento',NEW.id_procedimiento,'codigo',NEW.codigo,'titulo',NEW.titulo,'id_area',NEW.id_area,'contenido',NEW.contenido,'palabras_clave',NEW.palabras_clave,'id_fuente',NEW.id_fuente,'version',NEW.version,'fecha_vigencia',NEW.fecha_vigencia,'estado',NEW.estado))$$

CREATE TRIGGER trg_procedimiento_upd AFTER UPDATE ON procedimiento FOR EACH ROW
 CALL sp_auditar('procedimiento','UPDATE',CAST(NEW.id_procedimiento AS CHAR),JSON_OBJECT('id_procedimiento',OLD.id_procedimiento,'codigo',OLD.codigo,'titulo',OLD.titulo,'id_area',OLD.id_area,'contenido',OLD.contenido,'palabras_clave',OLD.palabras_clave,'id_fuente',OLD.id_fuente,'version',OLD.version,'fecha_vigencia',OLD.fecha_vigencia,'estado',OLD.estado),JSON_OBJECT('id_procedimiento',NEW.id_procedimiento,'codigo',NEW.codigo,'titulo',NEW.titulo,'id_area',NEW.id_area,'contenido',NEW.contenido,'palabras_clave',NEW.palabras_clave,'id_fuente',NEW.id_fuente,'version',NEW.version,'fecha_vigencia',NEW.fecha_vigencia,'estado',NEW.estado))$$

CREATE TRIGGER trg_procedimiento_del AFTER DELETE ON procedimiento FOR EACH ROW
 CALL sp_auditar('procedimiento','DELETE',CAST(OLD.id_procedimiento AS CHAR),JSON_OBJECT('id_procedimiento',OLD.id_procedimiento,'codigo',OLD.codigo,'titulo',OLD.titulo,'id_area',OLD.id_area,'contenido',OLD.contenido,'palabras_clave',OLD.palabras_clave,'id_fuente',OLD.id_fuente,'version',OLD.version,'fecha_vigencia',OLD.fecha_vigencia,'estado',OLD.estado),NULL)$$

CREATE TRIGGER trg_pedido_ins AFTER INSERT ON pedido FOR EACH ROW
 CALL sp_auditar('pedido','INSERT',CAST(NEW.id_pedido AS CHAR),NULL,JSON_OBJECT('id_pedido',NEW.id_pedido,'codigo',NEW.codigo,'cliente',NEW.cliente,'prenda',NEW.prenda,'cantidad',NEW.cantidad,'fecha_entrega',NEW.fecha_entrega,'id_area_actual',NEW.id_area_actual,'avance_pct',NEW.avance_pct,'estado',NEW.estado,'id_fuente',NEW.id_fuente,'prioridad',NEW.prioridad,'modo_seguimiento',NEW.modo_seguimiento,'creado_por',NEW.creado_por,'fecha_inicio_programada',NEW.fecha_inicio_programada))$$

CREATE TRIGGER trg_pedido_upd AFTER UPDATE ON pedido FOR EACH ROW
 CALL sp_auditar('pedido','UPDATE',CAST(NEW.id_pedido AS CHAR),JSON_OBJECT('id_pedido',OLD.id_pedido,'codigo',OLD.codigo,'cliente',OLD.cliente,'prenda',OLD.prenda,'cantidad',OLD.cantidad,'fecha_entrega',OLD.fecha_entrega,'id_area_actual',OLD.id_area_actual,'avance_pct',OLD.avance_pct,'estado',OLD.estado,'id_fuente',OLD.id_fuente,'prioridad',OLD.prioridad,'modo_seguimiento',OLD.modo_seguimiento,'creado_por',OLD.creado_por,'fecha_inicio_programada',OLD.fecha_inicio_programada),JSON_OBJECT('id_pedido',NEW.id_pedido,'codigo',NEW.codigo,'cliente',NEW.cliente,'prenda',NEW.prenda,'cantidad',NEW.cantidad,'fecha_entrega',NEW.fecha_entrega,'id_area_actual',NEW.id_area_actual,'avance_pct',NEW.avance_pct,'estado',NEW.estado,'id_fuente',NEW.id_fuente,'prioridad',NEW.prioridad,'modo_seguimiento',NEW.modo_seguimiento,'creado_por',NEW.creado_por,'fecha_inicio_programada',NEW.fecha_inicio_programada))$$

CREATE TRIGGER trg_pedido_del AFTER DELETE ON pedido FOR EACH ROW
 CALL sp_auditar('pedido','DELETE',CAST(OLD.id_pedido AS CHAR),JSON_OBJECT('id_pedido',OLD.id_pedido,'codigo',OLD.codigo,'cliente',OLD.cliente,'prenda',OLD.prenda,'cantidad',OLD.cantidad,'fecha_entrega',OLD.fecha_entrega,'id_area_actual',OLD.id_area_actual,'avance_pct',OLD.avance_pct,'estado',OLD.estado,'id_fuente',OLD.id_fuente,'prioridad',OLD.prioridad,'modo_seguimiento',OLD.modo_seguimiento,'creado_por',OLD.creado_por,'fecha_inicio_programada',OLD.fecha_inicio_programada),NULL)$$

CREATE TRIGGER trg_pedido_avance_ins AFTER INSERT ON pedido_avance FOR EACH ROW
 CALL sp_auditar('pedido_avance','INSERT',CAST(NEW.id_avance AS CHAR),NULL,JSON_OBJECT('id_avance',NEW.id_avance,'id_pedido',NEW.id_pedido,'id_area',NEW.id_area,'avance_pct',NEW.avance_pct,'observacion',NEW.observacion,'id_usuario',NEW.id_usuario,'registrado_en',NEW.registrado_en))$$

CREATE TRIGGER trg_pedido_avance_upd AFTER UPDATE ON pedido_avance FOR EACH ROW
 CALL sp_auditar('pedido_avance','UPDATE',CAST(NEW.id_avance AS CHAR),JSON_OBJECT('id_avance',OLD.id_avance,'id_pedido',OLD.id_pedido,'id_area',OLD.id_area,'avance_pct',OLD.avance_pct,'observacion',OLD.observacion,'id_usuario',OLD.id_usuario,'registrado_en',OLD.registrado_en),JSON_OBJECT('id_avance',NEW.id_avance,'id_pedido',NEW.id_pedido,'id_area',NEW.id_area,'avance_pct',NEW.avance_pct,'observacion',NEW.observacion,'id_usuario',NEW.id_usuario,'registrado_en',NEW.registrado_en))$$

CREATE TRIGGER trg_pedido_avance_del AFTER DELETE ON pedido_avance FOR EACH ROW
 CALL sp_auditar('pedido_avance','DELETE',CAST(OLD.id_avance AS CHAR),JSON_OBJECT('id_avance',OLD.id_avance,'id_pedido',OLD.id_pedido,'id_area',OLD.id_area,'avance_pct',OLD.avance_pct,'observacion',OLD.observacion,'id_usuario',OLD.id_usuario,'registrado_en',OLD.registrado_en),NULL)$$

CREATE TRIGGER trg_tipo_incidencia_ins AFTER INSERT ON tipo_incidencia FOR EACH ROW
 CALL sp_auditar('tipo_incidencia','INSERT',CAST(NEW.id_tipo AS CHAR),NULL,JSON_OBJECT('id_tipo',NEW.id_tipo,'nombre',NEW.nombre,'descripcion',NEW.descripcion,'criticidad',NEW.criticidad,'id_rol',NEW.id_rol))$$

CREATE TRIGGER trg_tipo_incidencia_upd AFTER UPDATE ON tipo_incidencia FOR EACH ROW
 CALL sp_auditar('tipo_incidencia','UPDATE',CAST(NEW.id_tipo AS CHAR),JSON_OBJECT('id_tipo',OLD.id_tipo,'nombre',OLD.nombre,'descripcion',OLD.descripcion,'criticidad',OLD.criticidad,'id_rol',OLD.id_rol),JSON_OBJECT('id_tipo',NEW.id_tipo,'nombre',NEW.nombre,'descripcion',NEW.descripcion,'criticidad',NEW.criticidad,'id_rol',NEW.id_rol))$$

CREATE TRIGGER trg_tipo_incidencia_del AFTER DELETE ON tipo_incidencia FOR EACH ROW
 CALL sp_auditar('tipo_incidencia','DELETE',CAST(OLD.id_tipo AS CHAR),JSON_OBJECT('id_tipo',OLD.id_tipo,'nombre',OLD.nombre,'descripcion',OLD.descripcion,'criticidad',OLD.criticidad,'id_rol',OLD.id_rol),NULL)$$

CREATE TRIGGER trg_incidencia_ins AFTER INSERT ON incidencia FOR EACH ROW
 CALL sp_auditar('incidencia','INSERT',CAST(NEW.id_incidencia AS CHAR),NULL,JSON_OBJECT('id_incidencia',NEW.id_incidencia,'id_usuario',NEW.id_usuario,'id_tipo',NEW.id_tipo,'id_pedido',NEW.id_pedido,'descripcion',NEW.descripcion,'estado',NEW.estado,'atendido_por',NEW.atendido_por,'resolucion',NEW.resolucion,'cerrada_en',NEW.cerrada_en))$$

CREATE TRIGGER trg_incidencia_upd AFTER UPDATE ON incidencia FOR EACH ROW
 CALL sp_auditar('incidencia','UPDATE',CAST(NEW.id_incidencia AS CHAR),JSON_OBJECT('id_incidencia',OLD.id_incidencia,'id_usuario',OLD.id_usuario,'id_tipo',OLD.id_tipo,'id_pedido',OLD.id_pedido,'descripcion',OLD.descripcion,'estado',OLD.estado,'atendido_por',OLD.atendido_por,'resolucion',OLD.resolucion,'cerrada_en',OLD.cerrada_en),JSON_OBJECT('id_incidencia',NEW.id_incidencia,'id_usuario',NEW.id_usuario,'id_tipo',NEW.id_tipo,'id_pedido',NEW.id_pedido,'descripcion',NEW.descripcion,'estado',NEW.estado,'atendido_por',NEW.atendido_por,'resolucion',NEW.resolucion,'cerrada_en',NEW.cerrada_en))$$

CREATE TRIGGER trg_incidencia_del AFTER DELETE ON incidencia FOR EACH ROW
 CALL sp_auditar('incidencia','DELETE',CAST(OLD.id_incidencia AS CHAR),JSON_OBJECT('id_incidencia',OLD.id_incidencia,'id_usuario',OLD.id_usuario,'id_tipo',OLD.id_tipo,'id_pedido',OLD.id_pedido,'descripcion',OLD.descripcion,'estado',OLD.estado,'atendido_por',OLD.atendido_por,'resolucion',OLD.resolucion,'cerrada_en',OLD.cerrada_en),NULL)$$

CREATE TRIGGER trg_consulta_ins AFTER INSERT ON consulta FOR EACH ROW
 CALL sp_auditar('consulta','INSERT',CAST(NEW.id_consulta AS CHAR),NULL,JSON_OBJECT('id_consulta',NEW.id_consulta,'id_usuario',NEW.id_usuario,'tipo',NEW.tipo,'texto',NEW.texto,'respondida',NEW.respondida,'id_procedimiento',NEW.id_procedimiento,'id_pedido',NEW.id_pedido,'id_rol_derivado',NEW.id_rol_derivado))$$

CREATE TRIGGER trg_consulta_upd AFTER UPDATE ON consulta FOR EACH ROW
 CALL sp_auditar('consulta','UPDATE',CAST(NEW.id_consulta AS CHAR),JSON_OBJECT('id_consulta',OLD.id_consulta,'id_usuario',OLD.id_usuario,'tipo',OLD.tipo,'texto',OLD.texto,'respondida',OLD.respondida,'id_procedimiento',OLD.id_procedimiento,'id_pedido',OLD.id_pedido,'id_rol_derivado',OLD.id_rol_derivado),JSON_OBJECT('id_consulta',NEW.id_consulta,'id_usuario',NEW.id_usuario,'tipo',NEW.tipo,'texto',NEW.texto,'respondida',NEW.respondida,'id_procedimiento',NEW.id_procedimiento,'id_pedido',NEW.id_pedido,'id_rol_derivado',NEW.id_rol_derivado))$$

CREATE TRIGGER trg_consulta_del AFTER DELETE ON consulta FOR EACH ROW
 CALL sp_auditar('consulta','DELETE',CAST(OLD.id_consulta AS CHAR),JSON_OBJECT('id_consulta',OLD.id_consulta,'id_usuario',OLD.id_usuario,'tipo',OLD.tipo,'texto',OLD.texto,'respondida',OLD.respondida,'id_procedimiento',OLD.id_procedimiento,'id_pedido',OLD.id_pedido,'id_rol_derivado',OLD.id_rol_derivado),NULL)$$

CREATE TRIGGER trg_subetapa_ins AFTER INSERT ON subetapa FOR EACH ROW
 CALL sp_auditar('subetapa','INSERT',CAST(NEW.id_subetapa AS CHAR),NULL,JSON_OBJECT('id_subetapa',NEW.id_subetapa,'id_area',NEW.id_area,'nombre',NEW.nombre,'orden',NEW.orden,'activa',NEW.activa))$$

CREATE TRIGGER trg_subetapa_upd AFTER UPDATE ON subetapa FOR EACH ROW
 CALL sp_auditar('subetapa','UPDATE',CAST(NEW.id_subetapa AS CHAR),JSON_OBJECT('id_subetapa',OLD.id_subetapa,'id_area',OLD.id_area,'nombre',OLD.nombre,'orden',OLD.orden,'activa',OLD.activa),JSON_OBJECT('id_subetapa',NEW.id_subetapa,'id_area',NEW.id_area,'nombre',NEW.nombre,'orden',NEW.orden,'activa',NEW.activa))$$

CREATE TRIGGER trg_subetapa_del AFTER DELETE ON subetapa FOR EACH ROW
 CALL sp_auditar('subetapa','DELETE',CAST(OLD.id_subetapa AS CHAR),JSON_OBJECT('id_subetapa',OLD.id_subetapa,'id_area',OLD.id_area,'nombre',OLD.nombre,'orden',OLD.orden,'activa',OLD.activa),NULL)$$

CREATE TRIGGER trg_usuario_subetapa_ins AFTER INSERT ON usuario_subetapa FOR EACH ROW
 CALL sp_auditar('usuario_subetapa','INSERT',CONCAT(NEW.id_usuario,':',NEW.id_subetapa),NULL,JSON_OBJECT('id_usuario',NEW.id_usuario,'id_subetapa',NEW.id_subetapa,'habilitado',NEW.habilitado))$$

CREATE TRIGGER trg_usuario_subetapa_upd AFTER UPDATE ON usuario_subetapa FOR EACH ROW
 CALL sp_auditar('usuario_subetapa','UPDATE',CONCAT(NEW.id_usuario,':',NEW.id_subetapa),JSON_OBJECT('id_usuario',OLD.id_usuario,'id_subetapa',OLD.id_subetapa,'habilitado',OLD.habilitado),JSON_OBJECT('id_usuario',NEW.id_usuario,'id_subetapa',NEW.id_subetapa,'habilitado',NEW.habilitado))$$

CREATE TRIGGER trg_usuario_subetapa_del AFTER DELETE ON usuario_subetapa FOR EACH ROW
 CALL sp_auditar('usuario_subetapa','DELETE',CONCAT(OLD.id_usuario,':',OLD.id_subetapa),JSON_OBJECT('id_usuario',OLD.id_usuario,'id_subetapa',OLD.id_subetapa,'habilitado',OLD.habilitado),NULL)$$

CREATE TRIGGER trg_pedido_subetapa_ins AFTER INSERT ON pedido_subetapa FOR EACH ROW
 CALL sp_auditar('pedido_subetapa','INSERT',CAST(NEW.id_pedido_subetapa AS CHAR),NULL,JSON_OBJECT('id_pedido_subetapa',NEW.id_pedido_subetapa,'id_pedido',NEW.id_pedido,'id_subetapa',NEW.id_subetapa,'secuencia',NEW.secuencia,'estado',NEW.estado,'iniciada_en',NEW.iniciada_en,'validada_en',NEW.validada_en,'validada_por',NEW.validada_por))$$

CREATE TRIGGER trg_pedido_subetapa_upd AFTER UPDATE ON pedido_subetapa FOR EACH ROW
 CALL sp_auditar('pedido_subetapa','UPDATE',CAST(NEW.id_pedido_subetapa AS CHAR),JSON_OBJECT('id_pedido_subetapa',OLD.id_pedido_subetapa,'id_pedido',OLD.id_pedido,'id_subetapa',OLD.id_subetapa,'secuencia',OLD.secuencia,'estado',OLD.estado,'iniciada_en',OLD.iniciada_en,'validada_en',OLD.validada_en,'validada_por',OLD.validada_por),JSON_OBJECT('id_pedido_subetapa',NEW.id_pedido_subetapa,'id_pedido',NEW.id_pedido,'id_subetapa',NEW.id_subetapa,'secuencia',NEW.secuencia,'estado',NEW.estado,'iniciada_en',NEW.iniciada_en,'validada_en',NEW.validada_en,'validada_por',NEW.validada_por))$$

CREATE TRIGGER trg_pedido_subetapa_del AFTER DELETE ON pedido_subetapa FOR EACH ROW
 CALL sp_auditar('pedido_subetapa','DELETE',CAST(OLD.id_pedido_subetapa AS CHAR),JSON_OBJECT('id_pedido_subetapa',OLD.id_pedido_subetapa,'id_pedido',OLD.id_pedido,'id_subetapa',OLD.id_subetapa,'secuencia',OLD.secuencia,'estado',OLD.estado,'iniciada_en',OLD.iniciada_en,'validada_en',OLD.validada_en,'validada_por',OLD.validada_por),NULL)$$

CREATE TRIGGER trg_asignacion_pedido_ins AFTER INSERT ON asignacion_pedido FOR EACH ROW
 CALL sp_auditar('asignacion_pedido','INSERT',CAST(NEW.id_asignacion AS CHAR),NULL,JSON_OBJECT('id_asignacion',NEW.id_asignacion,'id_pedido_subetapa',NEW.id_pedido_subetapa,'id_operario',NEW.id_operario,'asignado_por',NEW.asignado_por,'estado',NEW.estado,'asignada_en',NEW.asignada_en,'enviada_en',NEW.enviada_en,'observacion',NEW.observacion))$$

CREATE TRIGGER trg_asignacion_pedido_upd AFTER UPDATE ON asignacion_pedido FOR EACH ROW
 CALL sp_auditar('asignacion_pedido','UPDATE',CAST(NEW.id_asignacion AS CHAR),JSON_OBJECT('id_asignacion',OLD.id_asignacion,'id_pedido_subetapa',OLD.id_pedido_subetapa,'id_operario',OLD.id_operario,'asignado_por',OLD.asignado_por,'estado',OLD.estado,'asignada_en',OLD.asignada_en,'enviada_en',OLD.enviada_en,'observacion',OLD.observacion),JSON_OBJECT('id_asignacion',NEW.id_asignacion,'id_pedido_subetapa',NEW.id_pedido_subetapa,'id_operario',NEW.id_operario,'asignado_por',NEW.asignado_por,'estado',NEW.estado,'asignada_en',NEW.asignada_en,'enviada_en',NEW.enviada_en,'observacion',NEW.observacion))$$

CREATE TRIGGER trg_asignacion_pedido_del AFTER DELETE ON asignacion_pedido FOR EACH ROW
 CALL sp_auditar('asignacion_pedido','DELETE',CAST(OLD.id_asignacion AS CHAR),JSON_OBJECT('id_asignacion',OLD.id_asignacion,'id_pedido_subetapa',OLD.id_pedido_subetapa,'id_operario',OLD.id_operario,'asignado_por',OLD.asignado_por,'estado',OLD.estado,'asignada_en',OLD.asignada_en,'enviada_en',OLD.enviada_en,'observacion',OLD.observacion),NULL)$$

CREATE TRIGGER trg_validacion_subetapa_ins AFTER INSERT ON validacion_subetapa FOR EACH ROW
 CALL sp_auditar('validacion_subetapa','INSERT',CAST(NEW.id_validacion AS CHAR),NULL,JSON_OBJECT('id_validacion',NEW.id_validacion,'id_pedido_subetapa',NEW.id_pedido_subetapa,'id_supervisor',NEW.id_supervisor,'decision',NEW.decision,'observacion',NEW.observacion,'fecha',NEW.fecha))$$

CREATE TRIGGER trg_validacion_subetapa_upd AFTER UPDATE ON validacion_subetapa FOR EACH ROW
 CALL sp_auditar('validacion_subetapa','UPDATE',CAST(NEW.id_validacion AS CHAR),JSON_OBJECT('id_validacion',OLD.id_validacion,'id_pedido_subetapa',OLD.id_pedido_subetapa,'id_supervisor',OLD.id_supervisor,'decision',OLD.decision,'observacion',OLD.observacion,'fecha',OLD.fecha),JSON_OBJECT('id_validacion',NEW.id_validacion,'id_pedido_subetapa',NEW.id_pedido_subetapa,'id_supervisor',NEW.id_supervisor,'decision',NEW.decision,'observacion',NEW.observacion,'fecha',NEW.fecha))$$

CREATE TRIGGER trg_validacion_subetapa_del AFTER DELETE ON validacion_subetapa FOR EACH ROW
 CALL sp_auditar('validacion_subetapa','DELETE',CAST(OLD.id_validacion AS CHAR),JSON_OBJECT('id_validacion',OLD.id_validacion,'id_pedido_subetapa',OLD.id_pedido_subetapa,'id_supervisor',OLD.id_supervisor,'decision',OLD.decision,'observacion',OLD.observacion,'fecha',OLD.fecha),NULL)$$

CREATE TRIGGER trg_notificacion_ins AFTER INSERT ON notificacion FOR EACH ROW
 CALL sp_auditar('notificacion','INSERT',CAST(NEW.id_notificacion AS CHAR),NULL,JSON_OBJECT('id_notificacion',NEW.id_notificacion,'id_usuario',NEW.id_usuario,'id_pedido',NEW.id_pedido,'mensaje',NEW.mensaje,'leida_en',NEW.leida_en))$$

CREATE TRIGGER trg_notificacion_upd AFTER UPDATE ON notificacion FOR EACH ROW
 CALL sp_auditar('notificacion','UPDATE',CAST(NEW.id_notificacion AS CHAR),JSON_OBJECT('id_notificacion',OLD.id_notificacion,'id_usuario',OLD.id_usuario,'id_pedido',OLD.id_pedido,'mensaje',OLD.mensaje,'leida_en',OLD.leida_en),JSON_OBJECT('id_notificacion',NEW.id_notificacion,'id_usuario',NEW.id_usuario,'id_pedido',NEW.id_pedido,'mensaje',NEW.mensaje,'leida_en',NEW.leida_en))$$

CREATE TRIGGER trg_notificacion_del AFTER DELETE ON notificacion FOR EACH ROW
 CALL sp_auditar('notificacion','DELETE',CAST(OLD.id_notificacion AS CHAR),JSON_OBJECT('id_notificacion',OLD.id_notificacion,'id_usuario',OLD.id_usuario,'id_pedido',OLD.id_pedido,'mensaje',OLD.mensaje,'leida_en',OLD.leida_en),NULL)$$

CREATE TRIGGER trg_credencial_app_ins AFTER INSERT ON credencial_app FOR EACH ROW
 CALL sp_auditar('credencial_app','INSERT',CAST(NEW.id_usuario AS CHAR),NULL,JSON_OBJECT('id_usuario',NEW.id_usuario,'intentos_fallidos',NEW.intentos_fallidos,'bloqueado_hasta',NEW.bloqueado_hasta,'cambiar_clave',NEW.cambiar_clave,'actualizado_en',NEW.actualizado_en))$$

CREATE TRIGGER trg_credencial_app_upd AFTER UPDATE ON credencial_app FOR EACH ROW
 CALL sp_auditar('credencial_app','UPDATE',CAST(NEW.id_usuario AS CHAR),JSON_OBJECT('id_usuario',OLD.id_usuario,'intentos_fallidos',OLD.intentos_fallidos,'bloqueado_hasta',OLD.bloqueado_hasta,'cambiar_clave',OLD.cambiar_clave,'actualizado_en',OLD.actualizado_en),JSON_OBJECT('id_usuario',NEW.id_usuario,'intentos_fallidos',NEW.intentos_fallidos,'bloqueado_hasta',NEW.bloqueado_hasta,'cambiar_clave',NEW.cambiar_clave,'actualizado_en',NEW.actualizado_en))$$

CREATE TRIGGER trg_credencial_app_del AFTER DELETE ON credencial_app FOR EACH ROW
 CALL sp_auditar('credencial_app','DELETE',CAST(OLD.id_usuario AS CHAR),JSON_OBJECT('id_usuario',OLD.id_usuario,'intentos_fallidos',OLD.intentos_fallidos,'bloqueado_hasta',OLD.bloqueado_hasta,'cambiar_clave',OLD.cambiar_clave,'actualizado_en',OLD.actualizado_en),NULL)$$

DELIMITER ;
-- Datos originales simulados (IDs y relaciones preservados).
SET @tdv_actor_id = NULL;

INSERT INTO area (nombre, orden_proceso) VALUES
 ('Tejeduría', 10),
 ('Tintorería', 20),
 ('Corte', 30),
 ('Costura', 50),
 ('Acabados', 60),
 ('Empaque', 80),
 ('Almacén de Hilados', 5),
 ('Estampado y Bordado', 40),
 ('Control de Calidad', 70),
 ('Despacho', 90),
 ('Mantenimiento', 95),
 ('Planeamiento y Control', 99);

INSERT INTO rol_responsable (nombre, id_area, es_jefe_area, contacto) VALUES
 ('Jefe de Tejeduría', 1, TRUE, 'Anexo 201 · tejeduria@textil-demo.pe'),
 ('Jefe de Tintorería', 2, TRUE, 'Anexo 202 · tintoreria@textil-demo.pe'),
 ('Jefe de Corte', 3, TRUE, 'Anexo 203 · corte@textil-demo.pe'),
 ('Jefe de Costura', 4, TRUE, 'Anexo 204 · costura@textil-demo.pe'),
 ('Jefe de Acabados', 5, TRUE, 'Anexo 205 · acabados@textil-demo.pe'),
 ('Jefe de Empaque', 6, TRUE, 'Anexo 206 · empaque@textil-demo.pe'),
 ('Analista de Planeamiento', 12, FALSE, 'Anexo 110 · planeamiento@textil-demo.pe'),
 ('Jefe de Calidad', 9, TRUE, 'Anexo 120 · calidad@textil-demo.pe'),
 ('Jefe de Mantenimiento', 11, TRUE, 'Anexo 130 · mantenimiento@textil-demo.pe'),
 ('Supervisor de Seguridad y Salud', NULL, FALSE, 'Anexo 140 · sst@textil-demo.pe'),
 ('Jefe de Almacén de Hilados', 7, TRUE, 'Anexo 200 · almacen@textil-demo.pe'),
 ('Jefe de Estampado y Bordado', 8, TRUE, 'Anexo 207 · estampado@textil-demo.pe'),
 ('Jefe de Despacho', 10, TRUE, 'Anexo 208 · despacho@textil-demo.pe'),
 ('Jefe de Planeamiento', 12, TRUE, 'Anexo 111 · jefe.planeamiento@textil-demo.pe'),
 ('Supervisor de Tejeduría turno A', 1, FALSE, 'Anexo 301 · sup.tejeduria.a@textil-demo.pe'),
 ('Supervisor de Tejeduría turno B', 1, FALSE, 'Anexo 302 · sup.tejeduria.b@textil-demo.pe'),
 ('Supervisor de Tejeduría turno C', 1, FALSE, 'Anexo 303 · sup.tejeduria.c@textil-demo.pe'),
 ('Supervisor de Tintorería turno A', 2, FALSE, 'Anexo 304 · sup.tintoreria.a@textil-demo.pe'),
 ('Supervisor de Tintorería turno B', 2, FALSE, 'Anexo 305 · sup.tintoreria.b@textil-demo.pe'),
 ('Supervisor de Tintorería turno C', 2, FALSE, 'Anexo 306 · sup.tintoreria.c@textil-demo.pe'),
 ('Supervisor de Corte turno A', 3, FALSE, 'Anexo 307 · sup.corte.a@textil-demo.pe'),
 ('Supervisor de Corte turno B', 3, FALSE, 'Anexo 308 · sup.corte.b@textil-demo.pe'),
 ('Supervisor de Corte turno C', 3, FALSE, 'Anexo 309 · sup.corte.c@textil-demo.pe'),
 ('Supervisor de Estampado y Bordado turno A', 8, FALSE, 'Anexo 310 · sup.estampado.a@textil-demo.pe'),
 ('Supervisor de Estampado y Bordado turno B', 8, FALSE, 'Anexo 311 · sup.estampado.b@textil-demo.pe'),
 ('Supervisor de Costura turno A', 4, FALSE, 'Anexo 312 · sup.costura.a@textil-demo.pe'),
 ('Supervisor de Costura turno B', 4, FALSE, 'Anexo 313 · sup.costura.b@textil-demo.pe'),
 ('Supervisor de Costura turno C', 4, FALSE, 'Anexo 314 · sup.costura.c@textil-demo.pe'),
 ('Supervisor de Acabados turno A', 5, FALSE, 'Anexo 315 · sup.acabados.a@textil-demo.pe'),
 ('Supervisor de Acabados turno B', 5, FALSE, 'Anexo 316 · sup.acabados.b@textil-demo.pe'),
 ('Supervisor de Acabados turno C', 5, FALSE, 'Anexo 317 · sup.acabados.c@textil-demo.pe'),
 ('Supervisor de Control de Calidad turno A', 9, FALSE, 'Anexo 318 · sup.control.a@textil-demo.pe'),
 ('Supervisor de Control de Calidad turno B', 9, FALSE, 'Anexo 319 · sup.control.b@textil-demo.pe'),
 ('Supervisor de Control de Calidad turno C', 9, FALSE, 'Anexo 320 · sup.control.c@textil-demo.pe'),
 ('Supervisor de Empaque turno A', 6, FALSE, 'Anexo 321 · sup.empaque.a@textil-demo.pe'),
 ('Supervisor de Empaque turno B', 6, FALSE, 'Anexo 322 · sup.empaque.b@textil-demo.pe'),
 ('Supervisor de Empaque turno C', 6, FALSE, 'Anexo 323 · sup.empaque.c@textil-demo.pe'),
 ('Supervisor de Despacho turno A', 10, FALSE, 'Anexo 324 · sup.despacho.a@textil-demo.pe'),
 ('Supervisor de Despacho turno B', 10, FALSE, 'Anexo 325 · sup.despacho.b@textil-demo.pe'),
 ('Colorista de Laboratorio', 2, FALSE, 'Anexo 221 · laboratorio@textil-demo.pe'),
 ('Técnico Mecánico de Turno', 11, FALSE, 'Anexo 131 · mecanico@textil-demo.pe'),
 ('Técnico Electricista', 11, FALSE, 'Anexo 132 · electricista@textil-demo.pe'),
 ('Inspector de Calidad Final', 9, FALSE, 'Anexo 121 · auditoria.final@textil-demo.pe'),
 ('Programador de Producción', 12, FALSE, 'Anexo 112 · programacion@textil-demo.pe'),
 ('Médico Ocupacional', NULL, FALSE, 'Anexo 141 · topico@textil-demo.pe'),
 ('Coordinador de Logística de Exportación', 10, FALSE, 'Anexo 209 · exportaciones@textil-demo.pe'),
 ('Ingeniero de Procesos', NULL, FALSE, 'Anexo 113 · procesos@textil-demo.pe'),
 ('Jefe de Recursos Humanos', NULL, FALSE, 'Anexo 150 · rrhh@textil-demo.pe'),
 ('Analista de Sistemas (TI)', NULL, FALSE, 'Anexo 160 · soporte.ti@textil-demo.pe'),
 ('Brigadista de Emergencias', NULL, FALSE, 'Anexo 142 · brigada@textil-demo.pe');

INSERT INTO usuario_app (codigo_fotocheck, email, nombre, perfil, id_area, activo, creado_en) VALUES
 ('TDV-000101', 'operario.tintoreria@textil-demo.pe', 'Carlos Quispe', 'OPERARIO', 2, TRUE, '2026-03-01 08:00:00'),
 ('TDV-000102', 'operario.costura@textil-demo.pe', 'María Huamán', 'OPERARIO', 4, TRUE, '2026-03-05 08:00:00'),
 ('TDV-000201', 'supervisor.costura@textil-demo.pe', 'Rosa Tasayco', 'SUPERVISOR', 4, TRUE, '2026-03-09 08:00:00'),
 ('TDV-000202', 'supervisor.corte@textil-demo.pe', 'Jorge Pachas', 'SUPERVISOR', 3, TRUE, '2026-03-13 08:00:00'),
 ('TDV-000103', 'operario.tejeduria@textil-demo.pe', 'Luis Cahua', 'OPERARIO', 1, TRUE, '2026-03-17 08:00:00'),
 ('TDV-000104', NULL, 'Pedro Mendoza', 'OPERARIO', 4, TRUE, '2026-03-21 08:00:00'),
 ('TDV-000105', 'ana.ramos@textil-demo.pe', 'Ana Ramos', 'OPERARIO', 1, TRUE, '2026-03-25 08:00:00'),
 ('TDV-000106', NULL, 'José Hernández', 'OPERARIO', 2, TRUE, '2026-03-29 08:00:00'),
 ('TDV-000107', NULL, 'Lucía Cartagena', 'OPERARIO', 3, TRUE, '2026-04-02 08:00:00'),
 ('TDV-000108', 'miguel.torres@textil-demo.pe', 'Miguel Torres', 'OPERARIO', 8, TRUE, '2026-04-06 08:00:00'),
 ('TDV-000203', 'carmen.mendoza@textil-demo.pe', 'Carmen Mendoza', 'SUPERVISOR', 4, TRUE, '2026-04-10 08:00:00'),
 ('TDV-000109', NULL, 'Jhon Rojas', 'OPERARIO', 4, TRUE, '2026-04-14 08:00:00'),
 ('TDV-000110', 'elena.huarcaya@textil-demo.pe', 'Elena Huarcaya', 'OPERARIO', 4, TRUE, '2026-04-18 08:00:00'),
 ('TDV-000111', NULL, 'Raúl Pisconte', 'OPERARIO', 5, TRUE, '2026-04-22 08:00:00'),
 ('TDV-000112', NULL, 'Sofía Levano', 'OPERARIO', 9, TRUE, '2026-04-26 08:00:00'),
 ('TDV-000204', 'victor.yataco@textil-demo.pe', 'Víctor Yataco', 'SUPERVISOR', 6, TRUE, '2026-04-30 08:00:00'),
 ('TDV-000113', NULL, 'Gladys Ormeño', 'OPERARIO', 10, TRUE, '2026-05-04 08:00:00'),
 ('TDV-000114', NULL, 'César Sotelo', 'OPERARIO', 7, TRUE, '2026-05-08 08:00:00'),
 ('TDV-000115', 'yeni.bendezu@textil-demo.pe', 'Yeni Bendezú', 'OPERARIO', 1, TRUE, '2026-05-12 08:00:00'),
 ('TDV-000116', NULL, 'Wilmer Muñante', 'OPERARIO', 2, TRUE, '2026-05-16 08:00:00'),
 ('TDV-000205', 'flor.avalos@textil-demo.pe', 'Flor Avalos', 'SUPERVISOR', 3, TRUE, '2026-05-20 08:00:00'),
 ('TDV-000117', 'hugo.matta@textil-demo.pe', 'Hugo Matta', 'OPERARIO', 8, TRUE, '2026-05-24 08:00:00'),
 ('TDV-000118', NULL, 'Diana Uribe', 'OPERARIO', 4, TRUE, '2026-05-28 08:00:00'),
 ('TDV-000119', NULL, 'Óscar Saravia', 'OPERARIO', 4, FALSE, '2026-06-01 08:00:00'),
 ('TDV-000120', 'rocio.cabrera@textil-demo.pe', 'Rocío Cabrera', 'OPERARIO', 4, TRUE, '2026-06-05 08:00:00'),
 ('TDV-000206', 'martin.napa@textil-demo.pe', 'Martín Napa', 'SUPERVISOR', 5, TRUE, '2026-06-09 08:00:00'),
 ('TDV-000121', NULL, 'Liz Lévano', 'OPERARIO', 9, TRUE, '2026-06-13 08:00:00'),
 ('TDV-000122', 'edwin.hernandez@textil-demo.pe', 'Edwin Hernández', 'OPERARIO', 6, TRUE, '2026-06-17 08:00:00'),
 ('TDV-000123', NULL, 'Karina Chacaltana', 'OPERARIO', 10, TRUE, '2026-06-21 08:00:00'),
 ('TDV-000124', NULL, 'Julio Donayre', 'OPERARIO', 7, TRUE, '2026-06-25 08:00:00'),
 ('TDV-000207', 'noemi.pena@textil-demo.pe', 'Noemí Peña', 'SUPERVISOR', 1, TRUE, '2026-06-29 08:00:00'),
 ('TDV-000125', NULL, 'Ángel Magallanes', 'OPERARIO', 2, TRUE, '2026-07-03 08:00:00'),
 ('TDV-000126', NULL, 'Milagros Quintana', 'OPERARIO', 3, TRUE, '2026-07-07 08:00:00'),
 ('TDV-000127', 'ronald.arce@textil-demo.pe', 'Ronald Arce', 'OPERARIO', 8, TRUE, '2026-07-11 08:00:00'),
 ('TDV-000128', NULL, 'Pilar Galindo', 'OPERARIO', 4, TRUE, '2026-07-15 08:00:00'),
 ('TDV-000208', 'fredy.vasquez@textil-demo.pe', 'Fredy Vasquez', 'SUPERVISOR', 4, TRUE, '2026-07-19 08:00:00'),
 ('TDV-000129', 'sandra.carbajal@textil-demo.pe', 'Sandra Carbajal', 'OPERARIO', 4, TRUE, '2026-07-23 08:00:00'),
 ('TDV-000130', NULL, 'Iván Palomino', 'OPERARIO', 5, TRUE, '2026-07-27 08:00:00'),
 ('TDV-000131', NULL, 'Nancy Cuya', 'OPERARIO', 9, TRUE, '2026-07-31 08:00:00'),
 ('TDV-000132', 'alberto.tipiani@textil-demo.pe', 'Alberto Tipiani', 'OPERARIO', 6, FALSE, '2026-08-04 08:00:00'),
 ('TDV-000209', 'gabriela.ventura@textil-demo.pe', 'Gabriela Ventura', 'SUPERVISOR', 10, TRUE, '2026-08-08 08:00:00'),
 ('TDV-000133', NULL, 'Hernán Alarcón', 'OPERARIO', 7, TRUE, '2026-08-12 08:00:00'),
 ('TDV-000134', 'paola.pachas@textil-demo.pe', 'Paola Pachas', 'OPERARIO', 1, TRUE, '2026-08-16 08:00:00'),
 ('TDV-000135', NULL, 'Renzo Tasayco', 'OPERARIO', 2, TRUE, '2026-08-20 08:00:00'),
 ('TDV-000136', NULL, 'Beatriz Gutiérrez', 'OPERARIO', 3, TRUE, '2026-08-24 08:00:00'),
 ('TDV-000210', 'wilfredo.mayuri@textil-demo.pe', 'Wilfredo Mayuri', 'SUPERVISOR', 8, TRUE, '2026-08-28 08:00:00'),
 ('TDV-000137', NULL, 'Katherine Anchante', 'OPERARIO', 4, TRUE, '2026-09-01 08:00:00'),
 ('TDV-000138', NULL, 'Samuel Félix', 'OPERARIO', 4, TRUE, '2026-09-05 08:00:00'),
 ('TDV-000139', 'irene.hijar@textil-demo.pe', 'Irene Hijar', 'OPERARIO', 4, TRUE, '2026-09-09 08:00:00'),
 ('TDV-000140', NULL, 'Nilton Ochoa', 'OPERARIO', 5, TRUE, '2026-09-13 08:00:00');

INSERT INTO fuente_documento (titulo, tipo, version, fecha_publicacion, ubicacion) VALUES
 ('Manual de Tintorería Reactiva', 'MANUAL', '3.1', '2026-08-15', '/docs/tintoreria/manual_v3.1.pdf'),
 ('Instructivo de Corte y Tendido', 'INSTRUCTIVO', '2.0', '2026-06-01', '/docs/corte/instructivo_v2.pdf'),
 ('Ficha Técnica de Costura Polo Piqué', 'FICHA_TECNICA', '1.4', '2026-09-20', '/docs/costura/ficha_polo_v1.4.pdf'),
 ('Política de Seguridad en Planta', 'POLITICA', '5.0', '2026-01-10', '/docs/sst/politica_v5.pdf'),
 ('Sistema de Planeamiento (simulado)', 'SISTEMA', '2026.12', '2026-12-01', 'ERP-PLAN-DEMO'),
 ('Manual de Tintorería Reactiva', 'MANUAL', '2.5', '2025-03-10', '/docs/tintoreria/manualdetintoreriareacti_v2.5.pdf'),
 ('Manual de Tintorería Reactiva', 'MANUAL', '3.0', '2026-02-02', '/docs/tintoreria/manualdetintoreriareacti_v3.0.pdf'),
 ('Instructivo de Corte y Tendido', 'INSTRUCTIVO', '1.3', '2025-05-20', '/docs/corte/instructivodecorteytendi_v1.3.pdf'),
 ('Ficha Técnica de Costura Polo Piqué', 'FICHA_TECNICA', '1.2', '2025-11-04', '/docs/costura/fichatecnicadecosturapol_v1.2.pdf'),
 ('Ficha Técnica de Costura Polo Piqué', 'FICHA_TECNICA', '1.3', '2026-04-18', '/docs/costura/fichatecnicadecosturapol_v1.3.pdf'),
 ('Política de Seguridad en Planta', 'POLITICA', '4.2', '2025-01-15', '/docs/sst/politicadeseguridadenpla_v4.2.pdf'),
 ('Sistema de Planeamiento (simulado)', 'SISTEMA', '2026.10', '2026-10-01', '/docs/erp/sistemadeplaneamiento(si_v2026.10.pdf'),
 ('Sistema de Planeamiento (simulado)', 'SISTEMA', '2026.11', '2026-11-02', '/docs/erp/sistemadeplaneamiento(si_v2026.11.pdf'),
 ('Manual de Tejeduría Circular', 'MANUAL', '1.0', '2025-07-01', '/docs/tejeduria/manualdetejeduriacircula_v1.0.pdf'),
 ('Manual de Tejeduría Circular', 'MANUAL', '2.0', '2026-05-12', '/docs/tejeduria/manualdetejeduriacircula_v2.0.pdf'),
 ('Instructivo de Cambio de Hilado', 'INSTRUCTIVO', '1.1', '2026-03-08', '/docs/tejeduria/instructivodecambiodehil_v1.1.pdf'),
 ('Ficha Técnica de Tejido Jersey 30/1', 'FICHA_TECNICA', '1.0', '2026-02-20', '/docs/tejeduria/fichatecnicadetejidojers_v1.0.pdf'),
 ('Ficha Técnica de Tejido Piqué 24/1', 'FICHA_TECNICA', '1.0', '2026-02-20', '/docs/tejeduria/fichatecnicadetejidopiqu_v1.0.pdf'),
 ('Manual de Laboratorio de Color', 'MANUAL', '1.5', '2026-01-25', '/docs/tintoreria/manualdelaboratoriodecol_v1.5.pdf'),
 ('Instructivo de Secado y Rameado', 'INSTRUCTIVO', '2.1', '2026-06-30', '/docs/tintoreria/instructivodesecadoyrame_v2.1.pdf'),
 ('Instructivo de Tizado y Optimización de Trazo', 'INSTRUCTIVO', '1.0', '2025-09-01', '/docs/corte/instructivodetizadoyopti_v1.0.pdf'),
 ('Instructivo de Tizado y Optimización de Trazo', 'INSTRUCTIVO', '1.2', '2026-07-14', '/docs/corte/instructivodetizadoyopti_v1.2.pdf'),
 ('Instructivo de Habilitado y Numerado de Piezas', 'INSTRUCTIVO', '1.0', '2026-03-03', '/docs/corte/instructivodehabilitadoy_v1.0.pdf'),
 ('Manual de Estampado Serigráfico', 'MANUAL', '1.0', '2025-10-10', '/docs/estampado/manualdeestampadoserigra_v1.0.pdf'),
 ('Manual de Estampado Serigráfico', 'MANUAL', '1.1', '2026-08-08', '/docs/estampado/manualdeestampadoserigra_v1.1.pdf'),
 ('Instructivo de Bordado Computarizado', 'INSTRUCTIVO', '1.0', '2026-04-04', '/docs/estampado/instructivodebordadocomp_v1.0.pdf'),
 ('Ficha Técnica de Costura Camiseta Pima', 'FICHA_TECNICA', '2.0', '2026-05-05', '/docs/costura/fichatecnicadecosturacam_v2.0.pdf'),
 ('Ficha Técnica de Costura Sudadera', 'FICHA_TECNICA', '1.1', '2026-07-07', '/docs/costura/fichatecnicadecosturasud_v1.1.pdf'),
 ('Manual de Balance de Línea de Costura', 'MANUAL', '1.0', '2026-01-12', '/docs/costura/manualdebalancedelineade_v1.0.pdf'),
 ('Instructivo de Planchado y Vaporizado', 'INSTRUCTIVO', '1.4', '2026-06-06', '/docs/acabados/instructivodeplanchadoyv_v1.4.pdf'),
 ('Instructivo de Etiquetado y Hangtag', 'INSTRUCTIVO', '2.0', '2026-09-09', '/docs/acabados/instructivodeetiquetadoy_v2.0.pdf'),
 ('Manual de Inspección AQL 2.5', 'MANUAL', '3.0', '2025-12-01', '/docs/calidad/manualdeinspeccionaql2.5_v3.0.pdf'),
 ('Manual de Inspección AQL 2.5', 'MANUAL', '3.1', '2026-10-15', '/docs/calidad/manualdeinspeccionaql2.5_v3.1.pdf'),
 ('Instructivo de Medición de Prendas', 'INSTRUCTIVO', '1.2', '2026-02-14', '/docs/calidad/instructivodemediciondep_v1.2.pdf'),
 ('Instructivo de Empaque por Talla y Color', 'INSTRUCTIVO', '1.3', '2026-05-25', '/docs/empaque/instructivodeempaqueport_v1.3.pdf'),
 ('Manual de Despacho de Exportación', 'MANUAL', '2.2', '2026-04-21', '/docs/despacho/manualdedespachodeexport_v2.2.pdf'),
 ('Instructivo de Recepción de Hilados', 'INSTRUCTIVO', '1.0', '2026-01-05', '/docs/almacen/instructivoderecepcionde_v1.0.pdf'),
 ('Plan de Mantenimiento Preventivo 2026', 'POLITICA', '1.0', '2026-01-02', '/docs/mantenimiento/plandemantenimientopreve_v1.0.pdf'),
 ('Manual de Máquinas de Costura', 'MANUAL', '1.6', '2026-03-30', '/docs/mantenimiento/manualdemaquinasdecostur_v1.6.pdf'),
 ('Reglamento Interno de Seguridad y Salud en el Trabajo', 'POLITICA', '2026', '2026-01-20', '/docs/sst/reglamentointernodesegur_v2026.pdf'),
 ('Plan de Respuesta ante Emergencias', 'POLITICA', '3.0', '2026-02-10', '/docs/sst/planderespuestaanteemerg_v3.0.pdf'),
 ('Instructivo de Manejo de Productos Químicos', 'INSTRUCTIVO', '1.2', '2026-03-15', '/docs/sst/instructivodemanejodepro_v1.2.pdf'),
 ('Procedimiento de Programación de Producción', 'MANUAL', '1.0', '2026-06-15', '/docs/planeamiento/procedimientodeprogramac_v1.0.pdf'),
 ('Ficha Técnica de Costura Polo Manga Larga', 'FICHA_TECNICA', '1.0', '2026-03-21', '/docs/costura/fichatecnicadecosturapol_v1.0.pdf'),
 ('Ficha Técnica de Costura Vestido Jersey', 'FICHA_TECNICA', '1.0', '2026-08-02', '/docs/costura/fichatecnicadecosturaves_v1.0.pdf'),
 ('Ficha Técnica de Prenda Deportiva', 'FICHA_TECNICA', '1.1', '2026-06-11', '/docs/costura/fichatecnicadeprendadepo_v1.1.pdf'),
 ('Manual de Acabados Textiles', 'MANUAL', '2.0', '2025-08-19', '/docs/acabados/manualdeacabadostextiles_v2.0.pdf'),
 ('Instructivo de Uso de Espectrofotómetro', 'INSTRUCTIVO', '1.0', '2026-01-28', '/docs/tintoreria/instructivodeusodeespect_v1.0.pdf'),
 ('Matriz de Responsables por Incidencia', 'POLITICA', '2.0', '2026-09-01', '/docs/gestion/matrizderesponsablespori_v2.0.pdf'),
 ('Registro de Inspección de Calidad (simulado)', 'SISTEMA', '2026.12', '2026-12-01', 'QMS-DEMO');

INSERT INTO procedimiento (codigo, titulo, id_area, contenido, palabras_clave, id_fuente, version, fecha_vigencia) VALUES
 ('PRO-TIN-001', 'Preparación del baño de teñido reactivo', 2, '1) Verificar receta en la orden. 2) Pesar colorante y auxiliares. 3) Cargar agua a 40 °C con relación de baño 1:8. 4) Agregar sal en 3 partes. 5) Subir a 60 °C y dosificar álcali en 30 min.', 'teñido tinte colorante baño receta temperatura reactivo', 1, '3.1', '2026-08-15'),
 ('PRO-TIN-002', 'Control de tono contra estándar', 2, '1) Tomar muestra al término del agotamiento. 2) Secar y comparar en cabina de luz D65. 3) Si Delta E > 1, informar al Jefe de Tintorería antes de corregir.', 'tono color estándar cabina luz delta reproceso', 1, '3.1', '2026-08-15'),
 ('PRO-COR-001', 'Tendido y corte de tela tubular', 3, '1) Reposar la tela 24 h. 2) Tender sin tensión, alineando orillos. 3) Verificar ancho útil. 4) Marcar con trazo aprobado. 5) Cortar con cuchilla vertical.', 'corte tendido tela tizado molde trazo cuchilla', 2, '2.0', '2026-06-01'),
 ('PRO-COS-001', 'Calibración de máquina remalladora', 4, '1) Apagar y bloquear la máquina. 2) Verificar tensión de hilos con muestra. 3) Ajustar diferencial según ficha técnica. 4) Coser muestra de 20 cm y validar con supervisor.', 'remalladora remallado máquina tensión hilo puntada calibrar', 3, '1.4', '2026-09-20'),
 ('PRO-COS-002', 'Pegado de cuello en polo piqué', 4, '1) Revisar piezas de cuello y tapeta. 2) Fijar cuello con recubridora. 3) Controlar simetría con plantilla. 4) Registrar defectos en hoja de control.', 'cuello polo piqué costura tapeta recubridora', 3, '1.4', '2026-09-20'),
 ('PRO-SST-001', 'Bloqueo de energía antes de mantenimiento', 4, '1) Avisar al supervisor. 2) Apagar y desconectar la máquina. 3) Colocar candado y tarjeta. 4) Verificar energía cero. Nunca retirar un candado ajeno.', 'seguridad bloqueo candado tarjeta energía mantenimiento accidente', 4, '5.0', '2026-01-10'),
 ('PRO-ALM-001', 'Recepción e inspección de hilados', 7, '1) Verificar guía y orden de compra. 2) Pesar conos por lote. 3) Revisar título y humedad con muestra. 4) Rotular lote y registrar en kardex.', 'hilado recepción lote conos peso kardex', 37, '1.0', '2026-01-05'),
 ('PRO-ALM-002', 'Despacho de hilado a tejeduría', 7, '1) Revisar requerimiento de la orden. 2) Entregar primero el lote más antiguo (PEPS). 3) Registrar salida con número de pedido.', 'despacho hilado salida requerimiento lote', 37, '1.0', '2026-01-05'),
 ('PRO-ALM-003', 'Control de humedad del almacén', 7, '1) Leer el higrómetro al inicio de cada turno. 2) Mantener humedad entre 55 % y 65 %. 3) Reportar valores fuera de rango al jefe.', 'humedad higrómetro almacén condiciones hilado', 37, '1.0', '2026-01-05'),
 ('PRO-TEJ-001', 'Montaje de hilado en máquina circular', 1, '1) Confirmar ficha de tejido. 2) Colocar conos en fileta según título. 3) Pasar hilos por guías y alimentadores positivos. 4) Ajustar tensión de entrada.', 'montaje hilado circular fileta alimentador tensión', 15, '2.0', '2026-05-12'),
 ('PRO-TEJ-002', 'Cambio de hilado por nuevo pedido', 1, '1) Terminar el rollo en curso. 2) Retirar conos y limpiar fileta. 3) Montar el nuevo lote. 4) Tejer 2 m de prueba y validar densidad.', 'cambio hilado pedido lote prueba densidad', 16, '1.1', '2026-03-08'),
 ('PRO-TEJ-003', 'Control de densidad y gramaje del tejido', 1, '1) Cortar muestra circular de 100 cm². 2) Pesar en balanza analítica. 3) Comparar con ficha (±3 %). 4) Si está fuera de rango, ajustar longitud de malla.', 'gramaje densidad peso tejido muestra malla', 17, '1.0', '2026-02-20'),
 ('PRO-TEJ-004', 'Corrección de agujeros y carreras', 1, '1) Detener la máquina. 2) Ubicar la aguja dañada. 3) Reemplazar aguja y lengüeta. 4) Marcar el defecto en el rollo.', 'agujero carrera aguja defecto tejido máquina', 15, '2.0', '2026-05-12'),
 ('PRO-TEJ-005', 'Tejido de piqué para polos', 1, '1) Usar hilado 24/1 peinado. 2) Configurar levas de piqué. 3) Verificar gramaje 220 g/m². 4) Rotular rollos con pedido y lote.', 'piqué polo tejido levas gramaje', 18, '1.0', '2026-02-20'),
 ('PRO-TIN-003', 'Descrude y preblanqueo de tejido', 2, '1) Cargar tejido crudo. 2) Agregar detergente y peróxido. 3) Tratar a 98 °C por 40 min. 4) Enjuagar y neutralizar.', 'descrude preblanqueo crudo peróxido blanqueo', 7, '3.0', '2026-02-02'),
 ('PRO-TIN-004', 'Preparación de receta en laboratorio', 2, '1) Leer estándar del cliente. 2) Formular en espectrofotómetro. 3) Teñir muestra de 10 g. 4) Aprobar con Delta E ≤ 1.', 'receta laboratorio espectrofotómetro formulación muestra', 19, '1.5', '2026-01-25'),
 ('PRO-TIN-005', 'Reproceso por tono fuera de estándar', 2, '1) Confirmar desviación con el colorista. 2) Calcular adición o desmontaje. 3) Aplicar corrección en máquina. 4) Registrar el reproceso en la orden.', 'reproceso tono corrección desmontaje adición', 7, '3.0', '2026-02-02'),
 ('PRO-TIN-006', 'Secado y rameado de tela', 2, '1) Programar temperatura de rama a 150 °C. 2) Ajustar ancho según ficha. 3) Controlar sobrealimentación para revirado. 4) Medir encogimiento.', 'secado rama rameado ancho encogimiento', 20, '2.1', '2026-06-30'),
 ('PRO-TIN-007', 'Manejo seguro de colorantes y álcalis', 2, '1) Usar guantes de nitrilo, lentes y respirador. 2) Pesar en cabina extractora. 3) Disolver álcali sobre agua, nunca al revés. 4) Limpiar derrames con material absorbente.', 'químicos álcali colorante seguridad derrame EPP', 42, '1.2', '2026-03-15'),
 ('PRO-COR-002', 'Tizado y optimización de trazo', 3, '1) Cargar moldes aprobados en el sistema. 2) Generar trazo con eficiencia ≥ 85 %. 3) Imprimir en plóter. 4) Validar tallas con la orden.', 'tizado trazo moldes eficiencia plóter', 22, '1.2', '2026-07-14'),
 ('PRO-COR-003', 'Habilitado y numerado de piezas', 3, '1) Separar paquetes por talla. 2) Numerar piezas con etiqueta adhesiva. 3) Armar paquetes de 20 prendas. 4) Registrar ticket de paquete.', 'habilitado numerado paquetes piezas ticket talla', 23, '1.0', '2026-03-03'),
 ('PRO-COR-004', 'Afilado y cambio de cuchilla', 3, '1) Bloquear energía de la cortadora. 2) Retirar cubierta. 3) Cambiar o afilar cuchilla con guante anticorte. 4) Probar en retazo.', 'cuchilla afilado cortadora guante anticorte', 8, '1.3', '2025-05-20'),
 ('PRO-COR-005', 'Control de piezas cortadas', 3, '1) Medir 5 piezas por paquete contra molde. 2) Tolerancia ±3 mm. 3) Separar piezas con hueco o mancha. 4) Reportar mermas al supervisor.', 'medición piezas tolerancia merma molde', 8, '1.3', '2025-05-20'),
 ('PRO-EST-001', 'Preparación de pantalla serigráfica', 8, '1) Desengrasar malla. 2) Aplicar emulsión y secar. 3) Insolar con fotolito. 4) Revelar y revisar registro.', 'pantalla serigrafía emulsión insolado malla', 25, '1.1', '2026-08-08'),
 ('PRO-EST-002', 'Estampado con tinta plastisol', 8, '1) Fijar pieza en paleta. 2) Aplicar tinta con rasqueta a 75°. 3) Curar a 160 °C por 90 s. 4) Probar elasticidad y lavado.', 'estampado plastisol tinta curado rasqueta', 25, '1.1', '2026-08-08'),
 ('PRO-EST-003', 'Bordado de logo en máquina computarizada', 8, '1) Cargar diseño aprobado. 2) Colocar entretela y bastidor. 3) Verificar colores de hilo. 4) Bordar prueba y medir posición.', 'bordado logo bastidor entretela diseño', 26, '1.0', '2026-04-04'),
 ('PRO-COS-003', 'Balance de línea de costura', 4, '1) Tomar tiempos por operación. 2) Calcular minutos estándar por prenda. 3) Asignar operarios por cuello de botella. 4) Revisar cada 2 horas.', 'balance línea tiempos minutos estándar eficiencia', 29, '1.0', '2026-01-12'),
 ('PRO-COS-004', 'Costura de camiseta pima', 4, '1) Unir hombros con cinta. 2) Pegar cuello rib. 3) Pegar mangas y cerrar costados. 4) Basta de faldón con recubridora.', 'camiseta pima costura hombro manga basta', 27, '2.0', '2026-05-05'),
 ('PRO-COS-005', 'Costura de sudadera con capucha', 4, '1) Armar capucha y pasar cordón. 2) Pegar bolsillo canguro. 3) Unir mangas con remalladora 5 hilos. 4) Pegar puños y pretina.', 'sudadera capucha bolsillo puño pretina', 28, '1.1', '2026-07-07'),
 ('PRO-COS-006', 'Cambio de aguja en máquina recta', 4, '1) Apagar la máquina. 2) Aflojar tornillo de la barra. 3) Insertar aguja con ranura al frente. 4) Probar puntada en retazo.', 'aguja máquina recta cambio puntada', 39, '1.6', '2026-03-30'),
 ('PRO-COS-007', 'Control de calidad en línea', 4, '1) Revisar 7 prendas por hora por operario. 2) Marcar defecto con flecha. 3) Devolver al operario para reproceso. 4) Registrar en tablero.', 'calidad línea defecto reproceso inspección', 33, '3.1', '2026-10-15'),
 ('PRO-ACA-001', 'Planchado y vaporizado de prendas', 5, '1) Regular plancha según fibra. 2) Vaporizar sin presionar estampados. 3) Doblar con cartón guía. 4) Revisar brillo o marcas.', 'planchado vapor plancha doblado', 30, '1.4', '2026-06-06'),
 ('PRO-ACA-002', 'Colocación de etiquetas y hangtag', 5, '1) Verificar talla y composición. 2) Colocar etiqueta de cuidado. 3) Pistolear hangtag en la posición indicada. 4) Revisar código de barras del cliente.', 'etiqueta hangtag talla composición código', 31, '2.0', '2026-09-09'),
 ('PRO-ACA-003', 'Limpieza de hilos y manchas', 5, '1) Cortar hilos sueltos con tijera curva. 2) Aplicar quitamanchas solo en zona afectada. 3) Secar con aire. 4) Separar prendas con mancha persistente.', 'hilos manchas limpieza quitamanchas', 30, '1.4', '2026-06-06'),
 ('PRO-CAL-001', 'Inspección final por muestreo AQL', 9, '1) Determinar tamaño de muestra por lote. 2) Inspeccionar medidas, costuras y color. 3) Aceptar si defectos ≤ AQL 2.5. 4) Registrar resultado en el sistema.', 'inspección AQL muestreo lote aceptación', 33, '3.1', '2026-10-15'),
 ('PRO-CAL-002', 'Medición de prendas contra tabla de medidas', 9, '1) Extender prenda sin tensión. 2) Medir pecho, largo y manga. 3) Comparar con tolerancia del cliente. 4) Reportar desviaciones.', 'medidas medición tolerancia pecho largo manga', 34, '1.2', '2026-02-14'),
 ('PRO-CAL-003', 'Prueba de encogimiento y revirado', 9, '1) Marcar cuadro de 50 cm. 2) Lavar según norma del cliente. 3) Secar y medir. 4) Aceptar encogimiento ≤ 5 %.', 'encogimiento revirado lavado prueba', 33, '3.1', '2026-10-15'),
 ('PRO-CAL-004', 'Tratamiento de lote rechazado', 9, '1) Identificar lote con etiqueta roja. 2) Informar a Planeamiento y al área origen. 3) Definir reproceso con el Jefe de Calidad. 4) Reinspeccionar al 100 %.', 'rechazo lote reproceso reinspección', 33, '3.1', '2026-10-15'),
 ('PRO-EMP-001', 'Empaque por talla y color', 6, '1) Agrupar prendas según packing list. 2) Embolsar individualmente. 3) Armar caja por talla y color. 4) Pesar y rotular caja.', 'empaque caja talla color packing', 35, '1.3', '2026-05-25'),
 ('PRO-EMP-002', 'Rotulado de cajas de exportación', 6, '1) Imprimir rótulo con pedido y destino. 2) Colocar en dos caras de la caja. 3) Escanear código de caja. 4) Verificar contra packing list.', 'rótulo caja exportación código destino', 35, '1.3', '2026-05-25'),
 ('PRO-DES-001', 'Preparación de packing list y guía', 10, '1) Consolidar cajas del pedido. 2) Generar packing list desde el sistema. 3) Emitir guía de remisión. 4) Firmar conformidad con transportista.', 'packing list guía remisión transportista', 36, '2.2', '2026-04-21'),
 ('PRO-DES-002', 'Carga de contenedor', 10, '1) Inspeccionar contenedor limpio y seco. 2) Cargar por orden de packing. 3) Tomar fotos de cada fila. 4) Colocar precinto y registrar número.', 'contenedor carga precinto exportación', 36, '2.2', '2026-04-21'),
 ('PRO-MAN-001', 'Mantenimiento preventivo de máquina circular', 11, '1) Bloquear energía. 2) Limpiar pelusa con aire. 3) Lubricar cilindro y platinas. 4) Revisar agujas y registrar en la ficha.', 'preventivo circular lubricar limpieza agujas', 38, '1.0', '2026-01-02'),
 ('PRO-MAN-002', 'Atención de falla en máquina de costura', 11, '1) Recibir aviso con número de máquina. 2) Diagnosticar con el operario. 3) Reparar o cambiar por máquina de respaldo. 4) Cerrar orden de trabajo.', 'falla máquina costura reparación orden trabajo', 39, '1.6', '2026-03-30'),
 ('PRO-PLA-001', 'Programación semanal de producción', 12, '1) Revisar pedidos confirmados y fechas. 2) Asignar capacidad por área. 3) Publicar programa el viernes. 4) Ajustar diariamente según avance.', 'programación capacidad pedidos semanal', 43, '1.0', '2026-06-15'),
 ('PRO-PLA-002', 'Actualización de avance de pedidos', 12, '1) Recibir reportes de cada área al cierre de turno. 2) Registrar avance en el sistema. 3) Marcar pedidos en riesgo. 4) Informar retrasos al cliente interno.', 'avance pedidos reporte riesgo retraso', 43, '1.0', '2026-06-15'),
 ('PRO-SST-002', 'Uso de equipos de protección personal', 4, '1) Usar protector auditivo en tejeduría. 2) Guante anticorte en corte. 3) Mascarilla en tintorería. 4) Reportar EPP dañado al supervisor.', 'EPP protección guante auditivo mascarilla', 40, '2026', '2026-01-20'),
 ('PRO-SST-003', 'Actuación ante derrame químico', 2, '1) Alejar al personal. 2) Usar kit antiderrame. 3) Contener con material absorbente. 4) Avisar a Seguridad y Salud.', 'derrame químico emergencia kit', 41, '3.0', '2026-02-10'),
 ('PRO-SST-004', 'Evacuación ante sismo o incendio', 1, '1) Detener la máquina. 2) Seguir la ruta señalizada. 3) Ir al punto de reunión. 4) No regresar hasta la indicación del brigadista.', 'evacuación sismo incendio emergencia brigada', 41, '3.0', '2026-02-10'),
 ('PRO-SST-005', 'Reporte de accidente o incidente', 3, '1) Atender al lesionado y llamar al tópico. 2) Asegurar la zona. 3) Informar al supervisor en el turno. 4) Registrar el reporte en 24 h.', 'accidente incidente lesión tópico reporte', 40, '2026', '2026-01-20');

INSERT INTO pedido (codigo, cliente, prenda, cantidad, fecha_entrega, id_area_actual, avance_pct, estado, id_fuente, actualizado_en) VALUES
 ('PED-2026-0061', 'Cliente Norteamérica A', 'Polo piqué hombre', 3000, '2026-09-29', 10, 100, 'DESPACHADO', 5, '2026-09-22 18:00:00'),
 ('PED-2026-0062', 'Cliente Asia H', 'Camiseta pima estampada', 8000, '2026-10-10', 10, 100, 'DESPACHADO', 5, '2026-09-30 18:00:00'),
 ('PED-2026-0063', 'Cliente Sudamérica E', 'Polo deportivo', 15000, '2026-10-08', 10, 100, 'DESPACHADO', 5, '2026-10-03 18:00:00'),
 ('PED-2026-0064', 'Cliente Europa B', 'Camiseta niño estampada', 15000, '2026-10-16', 10, 100, 'DESPACHADO', 5, '2026-10-06 18:00:00'),
 ('PED-2026-0065', 'Cliente Europa I', 'Camiseta pima', 3000, '2026-10-14', 10, 100, 'DESPACHADO', 5, '2026-10-04 18:00:00'),
 ('PED-2026-0066', 'Cliente Europa F', 'Sudadera algodón', 5000, '2026-10-20', 10, 100, 'DESPACHADO', 5, '2026-10-13 18:00:00'),
 ('PED-2026-0067', 'Cliente Europa C', 'Polo cuello V mujer', 15000, '2026-10-20', 10, 100, 'DESPACHADO', 5, '2026-10-11 18:00:00'),
 ('PED-2026-0068', 'Cliente Norteamérica J', 'Polo piqué mujer', 10000, '2026-10-28', 10, 100, 'DESPACHADO', 5, '2026-10-19 18:00:00'),
 ('PED-2026-0069', 'Cliente Norteamérica G', 'Polo manga larga', 15000, '2026-10-22', 10, 100, 'DESPACHADO', 5, '2026-10-17 18:00:00'),
 ('PED-2026-0070', 'Cliente Norteamérica D', 'Vestido jersey', 12000, '2026-10-29', 10, 100, 'DESPACHADO', 5, '2026-10-20 18:00:00'),
 ('PED-2026-0071', 'Cliente Norteamérica A', 'Polo piqué hombre', 12000, '2026-10-29', 10, 100, 'DESPACHADO', 5, '2026-10-24 18:00:00'),
 ('PED-2026-0072', 'Cliente Asia H', 'Camiseta pima estampada', 5000, '2026-11-11', 10, 100, 'DESPACHADO', 5, '2026-11-01 18:00:00'),
 ('PED-2026-0073', 'Cliente Sudamérica E', 'Polo deportivo', 2500, '2026-11-13', 10, 100, 'DESPACHADO', 5, '2026-11-04 18:00:00'),
 ('PED-2026-0074', 'Cliente Europa B', 'Camiseta niño estampada', 3000, '2026-11-12', 10, 100, 'DESPACHADO', 5, '2026-11-07 18:00:00'),
 ('PED-2026-0075', 'Cliente Europa I', 'Camiseta pima', 3000, '2026-11-15', 10, 100, 'DESPACHADO', 5, '2026-11-05 18:00:00'),
 ('PED-2026-0076', 'Cliente Europa F', 'Sudadera algodón', 6000, '2026-11-23', 10, 100, 'DESPACHADO', 5, '2026-11-14 18:00:00'),
 ('PED-2026-0077', 'Cliente Europa C', 'Polo cuello V mujer', 3000, '2026-11-19', 10, 100, 'DESPACHADO', 5, '2026-11-12 18:00:00'),
 ('PED-2026-0078', 'Cliente Norteamérica J', 'Polo piqué mujer', 12000, '2026-11-29', 10, 100, 'DESPACHADO', 5, '2026-11-20 18:00:00'),
 ('PED-2026-0079', 'Cliente Norteamérica G', 'Polo manga larga', 2500, '2026-11-28', 10, 100, 'DESPACHADO', 5, '2026-11-18 18:00:00'),
 ('PED-2026-0080', 'Cliente Norteamérica D', 'Vestido jersey', 12000, '2026-11-28', 10, 100, 'DESPACHADO', 5, '2026-11-21 18:00:00'),
 ('PED-2026-0081', 'Cliente Norteamérica A', 'Polo piqué hombre', 8000, '2026-12-02', 10, 100, 'DESPACHADO', 5, '2026-11-25 18:00:00'),
 ('PED-2026-0082', 'Cliente Asia H', 'Camiseta pima estampada', 5000, '2026-12-08', 10, 100, 'DESPACHADO', 5, '2026-12-03 18:00:00'),
 ('PED-2026-0083', 'Cliente Sudamérica E', 'Polo deportivo', 10000, '2026-12-13', 10, 100, 'DESPACHADO', 5, '2026-12-06 18:00:00'),
 ('PED-2026-0084', 'Cliente Europa B', 'Camiseta niño estampada', 6000, '2026-12-16', 10, 100, 'DESPACHADO', 5, '2026-12-09 18:00:00'),
 ('PED-2026-0085', 'Cliente Europa I', 'Camiseta pima', 8000, '2026-12-14', 10, 100, 'DESPACHADO', 5, '2026-12-07 18:00:00'),
 ('PED-2026-0086', 'Cliente Europa F', 'Sudadera algodón', 8000, '2026-12-26', 10, 98, 'TERMINADO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0087', 'Cliente Europa C', 'Polo cuello V mujer', 10000, '2026-12-24', 10, 100, 'DESPACHADO', 5, '2026-12-14 07:00:00'),
 ('PED-2026-0088', 'Cliente Norteamérica J', 'Polo piqué mujer', 15000, '2027-01-01', 9, 90.25, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0089', 'Cliente Norteamérica G', 'Polo manga larga', 3000, '2026-12-27', 6, 93.5, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0104', 'Cliente Norteamérica D', 'Camiseta pima', 15000, '2026-12-28', 5, 85.0, 'EN_PROCESO', 5, '2026-12-07 18:00:00'),
 ('PED-2026-0090', 'Cliente Norteamérica D', 'Vestido jersey', 8000, '2026-12-30', 9, 88.5, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0091', 'Cliente Norteamérica A', 'Polo piqué hombre', 3000, '2027-01-06', 5, 80.0, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0092', 'Cliente Asia H', 'Camiseta pima estampada', 15000, '2027-01-14', 4, 64.67, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0093', 'Cliente Sudamérica E', 'Polo deportivo', 15000, '2027-01-12', 4, 60.67, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0106', 'Cliente Europa F', 'Polo manga larga', 6000, '2027-01-15', 4, 62.0, 'EN_PROCESO', 5, '2026-12-09 18:00:00'),
 ('PED-2026-0094', 'Cliente Europa B', 'Camiseta niño estampada', 6000, '2027-01-15', 4, 56.67, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0107', 'Cliente Norteamérica G', 'Polo piqué mujer', 4500, '2026-12-22', 4, 48.0, 'DETENIDO', 5, '2026-12-11 18:00:00'),
 ('PED-2026-0101', 'Cliente Norteamérica A', 'Polo piqué hombre', 12000, '2027-01-20', 4, 55.0, 'EN_PROCESO', 5, '2026-12-12 18:00:00'),
 ('PED-2026-0095', 'Cliente Europa I', 'Camiseta pima', 6000, '2027-01-15', 4, 56.67, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0105', 'Cliente Sudamérica E', 'Polo deportivo', 3000, '2026-12-20', 3, 40.0, 'DETENIDO', 5, '2026-12-05 18:00:00'),
 ('PED-2026-0096', 'Cliente Europa F', 'Sudadera algodón', 12000, '2027-01-27', 8, 48.0, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0097', 'Cliente Europa C', 'Polo cuello V mujer', 4000, '2027-01-22', 4, 45, 'EN_PROCESO', 5, '2026-12-14 07:00:00'),
 ('PED-2026-0098', 'Cliente Norteamérica J', 'Polo piqué mujer', 6000, '2027-02-02', 3, 36.0, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0099', 'Cliente Norteamérica G', 'Polo manga larga', 2500, '2027-01-28', 2, 27.86, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0102', 'Cliente Europa B', 'Polo cuello V mujer', 8000, '2027-01-10', 2, 20.0, 'EN_PROCESO', 5, '2026-12-12 18:00:00'),
 ('PED-2026-0100', 'Cliente Norteamérica D', 'Vestido jersey', 8000, '2027-02-02', 2, 21.43, 'EN_PROCESO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0103', 'Cliente Europa C', 'Sudadera algodón', 5000, '2027-02-05', 1, 5.0, 'PROGRAMADO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0108', 'Cliente Europa C', 'Polo piqué mujer', 5000, '2027-02-23', 1, 0, 'PROGRAMADO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0109', 'Cliente Europa F', 'Sudadera algodón', 5000, '2027-02-24', 1, 0, 'PROGRAMADO', 5, '2026-12-13 18:00:00'),
 ('PED-2026-0110', 'Cliente Europa I', 'Camiseta niño estampada', 5000, '2027-02-26', 1, 0, 'PROGRAMADO', 5, '2026-12-13 18:00:00');

INSERT INTO pedido_avance (registrado_en, id_pedido, id_area, avance_pct, observacion) VALUES
 ('2026-08-01 08:15:00', 1, 1, 0, 'Orden liberada a producción'),
 ('2026-08-04 08:00:00', 2, 1, 0, 'Orden liberada a producción'),
 ('2026-08-07 08:15:00', 3, 1, 0, 'Orden liberada a producción'),
 ('2026-08-09 22:30:00', 1, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-08-10 08:00:00', 4, 1, 0, 'Orden liberada a producción'),
 ('2026-08-12 22:15:00', 2, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-08-13 08:30:00', 5, 1, 0, 'Orden liberada a producción'),
 ('2026-08-15 22:45:00', 3, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-08-16 22:15:00', 1, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-08-17 08:00:00', 6, 1, 0, 'Orden liberada a producción'),
 ('2026-08-18 16:00:00', 4, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-08-19 18:45:00', 2, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-08-20 08:45:00', 7, 1, 0, 'Orden liberada a producción'),
 ('2026-08-21 17:30:00', 5, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-08-21 18:30:00', 1, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-08-22 18:30:00', 3, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-08-23 08:45:00', 8, 1, 0, 'Orden liberada a producción'),
 ('2026-08-24 18:15:00', 2, 3, 45, 'Corte completo: 400 paquetes habilitados'),
 ('2026-08-25 16:15:00', 4, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-08-25 17:15:00', 6, 1, 15, 'Tejido completo: 1100 kg en 44 rollos'),
 ('2026-08-26 08:45:00', 9, 1, 0, 'Orden liberada a producción'),
 ('2026-08-27 16:00:00', 3, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-08-28 16:45:00', 5, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-08-28 17:15:00', 7, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-08-29 08:15:00', 10, 1, 0, 'Orden liberada a producción'),
 ('2026-08-29 22:45:00', 2, 8, 50, 'Estampado/bordado terminado'),
 ('2026-08-30 18:30:00', 4, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-08-31 16:15:00', 8, 1, 15, 'Tejido completo: 2200 kg en 88 rollos'),
 ('2026-09-01 17:15:00', 6, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-09-01 18:45:00', 3, 8, 50, 'Estampado/bordado terminado'),
 ('2026-09-02 08:45:00', 11, 1, 0, 'Orden liberada a producción'),
 ('2026-09-02 16:45:00', 5, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-09-03 18:45:00', 9, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-09-04 16:45:00', 4, 8, 50, 'Estampado/bordado terminado'),
 ('2026-09-04 17:30:00', 7, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-09-05 08:15:00', 12, 1, 0, 'Orden liberada a producción'),
 ('2026-09-05 22:00:00', 1, 4, 70, 'Costura completa'),
 ('2026-09-06 18:30:00', 6, 3, 45, 'Corte completo: 250 paquetes habilitados'),
 ('2026-09-06 18:30:00', 10, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-09-07 16:15:00', 8, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-09-08 08:00:00', 13, 1, 0, 'Orden liberada a producción'),
 ('2026-09-09 22:45:00', 7, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-09-10 17:45:00', 9, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-09-10 18:30:00', 11, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-09-11 08:30:00', 14, 1, 0, 'Orden liberada a producción'),
 ('2026-09-11 17:00:00', 1, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-11 17:45:00', 6, 8, 50, 'Estampado/bordado terminado'),
 ('2026-09-12 16:30:00', 8, 3, 45, 'Corte completo: 500 paquetes habilitados'),
 ('2026-09-13 16:30:00', 10, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-09-13 18:00:00', 2, 4, 70, 'Costura completa'),
 ('2026-09-13 18:45:00', 12, 1, 15, 'Tejido completo: 1100 kg en 44 rollos'),
 ('2026-09-14 08:00:00', 15, 1, 0, 'Orden liberada a producción'),
 ('2026-09-15 16:00:00', 9, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-09-15 16:30:00', 1, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-09-16 17:00:00', 13, 1, 15, 'Tejido completo: 550 kg en 22 rollos'),
 ('2026-09-16 22:30:00', 3, 4, 70, 'Costura completa'),
 ('2026-09-17 18:00:00', 8, 8, 50, 'Estampado/bordado terminado'),
 ('2026-09-17 18:45:00', 5, 4, 70, 'Costura completa'),
 ('2026-09-17 22:15:00', 11, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-09-18 08:15:00', 16, 1, 0, 'Orden liberada a producción'),
 ('2026-09-18 16:30:00', 10, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-09-19 16:00:00', 2, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-19 18:30:00', 14, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-09-19 22:00:00', 4, 4, 70, 'Costura completa'),
 ('2026-09-19 22:15:00', 1, 6, 98, 'Empaque completo: 100 cajas'),
 ('2026-09-20 22:45:00', 12, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-09-21 08:00:00', 17, 1, 0, 'Orden liberada a producción'),
 ('2026-09-22 18:15:00', 3, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-22 18:15:00', 15, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-09-22 18:45:00', 11, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-09-22 22:45:00', 1, 10, 100, 'Despachado: contenedor precinto PE249330'),
 ('2026-09-23 16:30:00', 5, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-23 17:15:00', 13, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-09-23 22:15:00', 2, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-09-24 08:45:00', 18, 1, 0, 'Orden liberada a producción'),
 ('2026-09-24 22:15:00', 7, 4, 70, 'Costura completa'),
 ('2026-09-25 17:45:00', 4, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-25 22:45:00', 12, 3, 45, 'Corte completo: 250 paquetes habilitados'),
 ('2026-09-26 16:45:00', 3, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-09-26 16:45:00', 16, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-09-26 22:00:00', 14, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-09-26 22:15:00', 6, 4, 70, 'Costura completa'),
 ('2026-09-27 08:00:00', 19, 1, 0, 'Orden liberada a producción'),
 ('2026-09-27 17:00:00', 2, 6, 98, 'Empaque completo: 266 cajas'),
 ('2026-09-27 22:30:00', 5, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-09-28 18:45:00', 13, 3, 45, 'Corte completo: 125 paquetes habilitados'),
 ('2026-09-29 16:45:00', 17, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-09-29 17:30:00', 4, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-09-29 22:45:00', 15, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-09-30 08:45:00', 20, 1, 0, 'Orden liberada a producción'),
 ('2026-09-30 17:15:00', 12, 8, 50, 'Estampado/bordado terminado'),
 ('2026-09-30 17:30:00', 9, 4, 70, 'Costura completa'),
 ('2026-09-30 18:30:00', 7, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-09-30 22:00:00', 3, 6, 98, 'Empaque completo: 500 cajas'),
 ('2026-09-30 22:30:00', 2, 10, 100, 'Despachado: contenedor precinto PE826293'),
 ('2026-10-01 18:00:00', 14, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-10-01 18:15:00', 5, 6, 98, 'Empaque completo: 100 cajas'),
 ('2026-10-02 17:15:00', 8, 4, 70, 'Costura completa'),
 ('2026-10-02 17:30:00', 6, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-02 18:15:00', 18, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-10-03 16:45:00', 3, 10, 100, 'Despachado: contenedor precinto PE571224'),
 ('2026-10-03 16:45:00', 10, 4, 70, 'Costura completa'),
 ('2026-10-03 18:00:00', 13, 8, 50, 'Estampado/bordado terminado'),
 ('2026-10-03 18:45:00', 16, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-10-03 22:45:00', 4, 6, 98, 'Empaque completo: 500 cajas'),
 ('2026-10-04 08:30:00', 21, 1, 0, 'Orden liberada a producción'),
 ('2026-10-04 16:00:00', 5, 10, 100, 'Despachado: contenedor precinto PE441880'),
 ('2026-10-04 16:30:00', 15, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-10-04 22:45:00', 7, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-05 22:15:00', 19, 1, 15, 'Tejido completo: 550 kg en 22 rollos'),
 ('2026-10-06 16:15:00', 6, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-06 18:00:00', 9, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-06 18:45:00', 4, 10, 100, 'Despachado: contenedor precinto PE241920'),
 ('2026-10-06 18:45:00', 17, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-10-06 22:00:00', 14, 8, 50, 'Estampado/bordado terminado'),
 ('2026-10-07 08:15:00', 22, 1, 0, 'Orden liberada a producción'),
 ('2026-10-07 16:30:00', 11, 4, 70, 'Costura completa'),
 ('2026-10-08 16:00:00', 16, 3, 45, 'Corte completo: 300 paquetes habilitados'),
 ('2026-10-08 17:30:00', 8, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-08 18:00:00', 20, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-10-08 22:30:00', 7, 6, 98, 'Empaque completo: 500 cajas'),
 ('2026-10-09 22:15:00', 10, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-09 22:45:00', 18, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-10-10 08:30:00', 23, 1, 0, 'Orden liberada a producción'),
 ('2026-10-10 16:30:00', 9, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-10 17:00:00', 6, 6, 98, 'Empaque completo: 166 cajas'),
 ('2026-10-11 17:30:00', 7, 10, 100, 'Despachado: contenedor precinto PE590419'),
 ('2026-10-11 22:00:00', 17, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-10-12 17:15:00', 8, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-12 18:00:00', 21, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-10-12 18:30:00', 19, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-10-13 08:45:00', 24, 1, 0, 'Orden liberada a producción'),
 ('2026-10-13 16:15:00', 6, 10, 100, 'Despachado: contenedor precinto PE845480'),
 ('2026-10-13 17:45:00', 16, 8, 50, 'Estampado/bordado terminado'),
 ('2026-10-13 18:00:00', 10, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-13 22:00:00', 11, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-14 17:00:00', 18, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-10-14 17:30:00', 9, 6, 98, 'Empaque completo: 500 cajas'),
 ('2026-10-15 17:30:00', 20, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-10-15 17:45:00', 12, 4, 70, 'Costura completa'),
 ('2026-10-15 18:30:00', 22, 1, 15, 'Tejido completo: 1100 kg en 44 rollos'),
 ('2026-10-16 08:00:00', 25, 1, 0, 'Orden liberada a producción'),
 ('2026-10-16 18:45:00', 8, 6, 98, 'Empaque completo: 333 cajas'),
 ('2026-10-17 16:00:00', 11, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-17 16:45:00', 9, 10, 100, 'Despachado: contenedor precinto PE368565'),
 ('2026-10-17 17:30:00', 19, 3, 45, 'Corte completo: 125 paquetes habilitados'),
 ('2026-10-17 22:45:00', 10, 6, 98, 'Empaque completo: 400 cajas'),
 ('2026-10-18 16:45:00', 13, 4, 70, 'Costura completa'),
 ('2026-10-18 18:00:00', 23, 1, 15, 'Tejido completo: 2200 kg en 88 rollos'),
 ('2026-10-19 17:30:00', 21, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-10-19 18:15:00', 8, 10, 100, 'Despachado: contenedor precinto PE697515'),
 ('2026-10-19 22:15:00', 15, 4, 70, 'Costura completa'),
 ('2026-10-19 22:30:00', 18, 8, 50, 'Estampado/bordado terminado'),
 ('2026-10-20 08:30:00', 26, 1, 0, 'Orden liberada a producción'),
 ('2026-10-20 16:45:00', 10, 10, 100, 'Despachado: contenedor precinto PE808752'),
 ('2026-10-20 18:30:00', 20, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-10-21 16:15:00', 11, 6, 98, 'Empaque completo: 400 cajas'),
 ('2026-10-21 16:15:00', 12, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-21 16:30:00', 14, 4, 70, 'Costura completa'),
 ('2026-10-21 22:30:00', 24, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-10-22 18:30:00', 22, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-10-23 08:00:00', 27, 1, 0, 'Orden liberada a producción'),
 ('2026-10-24 16:15:00', 11, 10, 100, 'Despachado: contenedor precinto PE269999'),
 ('2026-10-24 16:30:00', 13, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-24 17:45:00', 21, 3, 45, 'Corte completo: 400 paquetes habilitados'),
 ('2026-10-24 22:30:00', 25, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-10-25 16:30:00', 23, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-10-25 17:30:00', 12, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-25 18:00:00', 15, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-26 08:30:00', 28, 1, 0, 'Orden liberada a producción'),
 ('2026-10-26 17:45:00', 17, 4, 70, 'Costura completa'),
 ('2026-10-27 22:15:00', 14, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-10-27 22:30:00', 22, 3, 45, 'Corte completo: 250 paquetes habilitados'),
 ('2026-10-28 16:15:00', 16, 4, 70, 'Costura completa'),
 ('2026-10-28 16:45:00', 26, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-10-28 17:00:00', 13, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-28 18:45:00', 24, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-10-29 08:00:00', 29, 1, 0, 'Orden liberada a producción'),
 ('2026-10-29 16:00:00', 12, 6, 98, 'Empaque completo: 166 cajas'),
 ('2026-10-29 17:00:00', 15, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-30 08:30:00', 30, 1, 0, 'Orden liberada a producción'),
 ('2026-10-30 18:45:00', 23, 3, 45, 'Corte completo: 500 paquetes habilitados'),
 ('2026-10-31 17:00:00', 27, 1, 15, 'Tejido completo: 2200 kg en 88 rollos'),
 ('2026-10-31 17:45:00', 14, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-10-31 17:45:00', 25, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-11-01 08:15:00', 31, 1, 0, 'Orden liberada a producción'),
 ('2026-11-01 18:30:00', 22, 8, 50, 'Estampado/bordado terminado'),
 ('2026-11-01 18:45:00', 13, 6, 98, 'Empaque completo: 83 cajas'),
 ('2026-11-01 18:45:00', 19, 4, 70, 'Costura completa'),
 ('2026-11-01 22:00:00', 12, 10, 100, 'Despachado: contenedor precinto PE667436'),
 ('2026-11-01 22:45:00', 17, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-02 18:30:00', 15, 6, 98, 'Empaque completo: 100 cajas'),
 ('2026-11-02 22:30:00', 24, 3, 45, 'Corte completo: 300 paquetes habilitados'),
 ('2026-11-03 18:00:00', 16, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-03 18:15:00', 18, 4, 70, 'Costura completa'),
 ('2026-11-03 18:15:00', 28, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-11-04 17:45:00', 23, 8, 50, 'Estampado/bordado terminado'),
 ('2026-11-04 18:15:00', 13, 10, 100, 'Despachado: contenedor precinto PE688870'),
 ('2026-11-04 18:45:00', 14, 6, 98, 'Empaque completo: 100 cajas'),
 ('2026-11-04 22:30:00', 26, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-11-04 22:45:00', 20, 4, 70, 'Costura completa'),
 ('2026-11-05 08:45:00', 32, 1, 0, 'Orden liberada a producción'),
 ('2026-11-05 16:30:00', 17, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-05 16:45:00', 25, 3, 45, 'Corte completo: 400 paquetes habilitados'),
 ('2026-11-05 17:15:00', 15, 10, 100, 'Despachado: contenedor precinto PE474575'),
 ('2026-11-06 16:45:00', 29, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-11-07 16:00:00', 14, 10, 100, 'Despachado: contenedor precinto PE244662'),
 ('2026-11-07 16:15:00', 27, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-11-07 17:00:00', 24, 8, 50, 'Estampado/bordado terminado'),
 ('2026-11-07 17:45:00', 30, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-11-07 18:00:00', 16, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-07 22:00:00', 19, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-08 08:00:00', 33, 1, 0, 'Orden liberada a producción'),
 ('2026-11-08 22:30:00', 21, 4, 70, 'Costura completa'),
 ('2026-11-09 16:30:00', 31, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-11-09 17:45:00', 26, 3, 45, 'Corte completo: 400 paquetes habilitados'),
 ('2026-11-09 22:00:00', 17, 6, 98, 'Empaque completo: 100 cajas'),
 ('2026-11-09 22:45:00', 18, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-10 16:00:00', 28, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-11-10 22:30:00', 20, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-11 08:15:00', 34, 1, 0, 'Orden liberada a producción'),
 ('2026-11-11 17:45:00', 16, 6, 98, 'Empaque completo: 200 cajas'),
 ('2026-11-11 18:15:00', 19, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-12 08:00:00', 35, 1, 0, 'Orden liberada a producción'),
 ('2026-11-12 17:00:00', 17, 10, 100, 'Despachado: contenedor precinto PE378191'),
 ('2026-11-12 17:15:00', 27, 3, 45, 'Corte completo: 500 paquetes habilitados'),
 ('2026-11-13 16:00:00', 29, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-11-13 17:45:00', 32, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-11-13 22:00:00', 18, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-14 08:30:00', 36, 1, 0, 'Orden liberada a producción'),
 ('2026-11-14 08:30:00', 37, 1, 0, 'Orden liberada a producción'),
 ('2026-11-14 16:15:00', 20, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-14 16:45:00', 16, 10, 100, 'Despachado: contenedor precinto PE232670'),
 ('2026-11-14 17:45:00', 21, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-14 18:15:00', 30, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-11-14 22:30:00', 26, 8, 50, 'Estampado/bordado terminado'),
 ('2026-11-15 08:00:00', 38, 1, 0, 'Orden liberada a producción'),
 ('2026-11-15 16:30:00', 19, 6, 98, 'Empaque completo: 83 cajas'),
 ('2026-11-15 17:45:00', 28, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-11-16 16:15:00', 31, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-11-16 17:15:00', 33, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-11-16 22:00:00', 22, 4, 70, 'Costura completa'),
 ('2026-11-17 08:45:00', 39, 1, 0, 'Orden liberada a producción'),
 ('2026-11-17 18:30:00', 18, 6, 98, 'Empaque completo: 400 cajas'),
 ('2026-11-18 08:15:00', 40, 1, 0, 'Orden liberada a producción'),
 ('2026-11-18 16:15:00', 20, 6, 98, 'Empaque completo: 400 cajas'),
 ('2026-11-18 16:15:00', 29, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-11-18 17:00:00', 19, 10, 100, 'Despachado: contenedor precinto PE811146'),
 ('2026-11-18 22:30:00', 21, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-19 16:00:00', 30, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-11-19 16:15:00', 34, 1, 15, 'Tejido completo: 3300 kg en 132 rollos'),
 ('2026-11-19 17:45:00', 23, 4, 70, 'Costura completa'),
 ('2026-11-20 16:15:00', 18, 10, 100, 'Despachado: contenedor precinto PE976238'),
 ('2026-11-20 16:15:00', 35, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-11-20 22:00:00', 25, 4, 70, 'Costura completa'),
 ('2026-11-20 22:15:00', 28, 8, 50, 'Estampado/bordado terminado'),
 ('2026-11-20 22:45:00', 32, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-11-21 08:30:00', 41, 1, 0, 'Orden liberada a producción'),
 ('2026-11-21 16:45:00', 20, 10, 100, 'Despachado: contenedor precinto PE442479'),
 ('2026-11-21 18:45:00', 31, 3, 45, 'Corte completo: 400 paquetes habilitados'),
 ('2026-11-22 16:15:00', 21, 6, 98, 'Empaque completo: 266 cajas'),
 ('2026-11-22 16:30:00', 24, 4, 70, 'Costura completa'),
 ('2026-11-22 17:45:00', 36, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-11-22 18:15:00', 37, 1, 15, 'Tejido completo: 990 kg en 40 rollos'),
 ('2026-11-22 22:15:00', 22, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-23 16:45:00', 33, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-11-23 22:30:00', 38, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-11-24 08:15:00', 42, 1, 0, 'Orden liberada a producción'),
 ('2026-11-25 16:45:00', 21, 10, 100, 'Despachado: contenedor precinto PE539915'),
 ('2026-11-25 17:15:00', 32, 3, 45, 'Corte completo: 150 paquetes habilitados'),
 ('2026-11-25 22:30:00', 39, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-11-25 22:45:00', 23, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-26 17:00:00', 25, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-26 17:30:00', 34, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-11-26 22:00:00', 22, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-26 22:30:00', 40, 1, 15, 'Tejido completo: 660 kg en 26 rollos'),
 ('2026-11-27 08:15:00', 43, 1, 0, 'Orden liberada a producción'),
 ('2026-11-27 17:00:00', 27, 4, 70, 'Costura completa'),
 ('2026-11-27 22:45:00', 35, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-11-28 18:45:00', 24, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-11-28 22:15:00', 33, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-11-29 16:15:00', 37, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-11-29 16:45:00', 41, 1, 15, 'Tejido completo: 2640 kg en 106 rollos'),
 ('2026-11-29 17:00:00', 23, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-29 17:30:00', 26, 4, 70, 'Costura completa'),
 ('2026-11-29 18:00:00', 36, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-11-30 08:15:00', 44, 1, 0, 'Orden liberada a producción'),
 ('2026-11-30 16:30:00', 25, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-11-30 17:00:00', 38, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-11-30 18:15:00', 22, 6, 98, 'Empaque completo: 166 cajas'),
 ('2026-12-01 08:00:00', 45, 1, 0, 'Orden liberada a producción'),
 ('2026-12-01 18:15:00', 34, 3, 45, 'Corte completo: 750 paquetes habilitados'),
 ('2026-12-02 17:15:00', 39, 2, 30, 'Teñido aprobado, Delta E 0.8'),
 ('2026-12-02 18:30:00', 24, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-12-02 22:30:00', 42, 1, 15, 'Tejido completo: 880 kg en 35 rollos'),
 ('2026-12-02 22:45:00', 35, 3, 45, 'Corte completo: 300 paquetes habilitados'),
 ('2026-12-03 08:30:00', 46, 1, 0, 'Orden liberada a producción'),
 ('2026-12-03 16:30:00', 33, 8, 50, 'Estampado/bordado terminado'),
 ('2026-12-03 17:30:00', 22, 10, 100, 'Despachado: contenedor precinto PE418837'),
 ('2026-12-03 17:30:00', 23, 6, 98, 'Empaque completo: 333 cajas'),
 ('2026-12-03 18:00:00', 40, 2, 30, 'Teñido aprobado, Delta E 0.6'),
 ('2026-12-03 22:30:00', 27, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-12-03 22:45:00', 29, 4, 70, 'Costura completa'),
 ('2026-12-04 16:00:00', 36, 3, 45, 'Corte completo: 300 paquetes habilitados'),
 ('2026-12-04 16:30:00', 37, 3, 45, 'Corte completo: 225 paquetes habilitados'),
 ('2026-12-04 16:45:00', 30, 4, 70, 'Costura completa'),
 ('2026-12-04 18:00:00', 25, 6, 98, 'Empaque completo: 266 cajas'),
 ('2026-12-05 17:30:00', 43, 1, 15, 'Tejido completo: 1320 kg en 53 rollos'),
 ('2026-12-05 17:45:00', 40, 3, 40.0, 'Detenido: falta de tela por reproceso de tono'),
 ('2026-12-05 18:00:00', 28, 4, 70, 'Costura completa'),
 ('2026-12-05 22:00:00', 26, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-12-05 22:00:00', 38, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-12-06 16:00:00', 31, 4, 70, 'Costura completa'),
 ('2026-12-06 16:30:00', 41, 2, 30, 'Teñido aprobado, Delta E 0.7'),
 ('2026-12-06 17:45:00', 23, 10, 100, 'Despachado: contenedor precinto PE549826'),
 ('2026-12-06 22:30:00', 24, 6, 98, 'Empaque completo: 200 cajas'),
 ('2026-12-06 22:30:00', 34, 8, 50, 'Estampado/bordado terminado'),
 ('2026-12-07 16:00:00', 25, 10, 100, 'Despachado: contenedor precinto PE444742'),
 ('2026-12-07 17:30:00', 30, 5, 85.0, 'En planchado y etiquetado'),
 ('2026-12-07 17:45:00', 27, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-12-07 18:15:00', 39, 3, 45, 'Corte completo: 300 paquetes habilitados'),
 ('2026-12-08 17:30:00', 44, 1, 15, 'Tejido completo: 550 kg en 22 rollos'),
 ('2026-12-09 16:45:00', 24, 10, 100, 'Despachado: contenedor precinto PE295634'),
 ('2026-12-09 17:00:00', 35, 4, 62.0, 'Costura de mangas'),
 ('2026-12-09 17:30:00', 45, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-12-09 18:15:00', 26, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-12-09 22:00:00', 29, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-12-09 22:30:00', 36, 8, 50, 'Estampado/bordado terminado'),
 ('2026-12-09 22:45:00', 42, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-12-10 16:00:00', 32, 4, 70, 'Costura completa'),
 ('2026-12-11 16:00:00', 28, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-12-11 16:15:00', 41, 3, 45, 'Corte completo: 600 paquetes habilitados'),
 ('2026-12-11 16:45:00', 46, 1, 15, 'Tejido completo: 1760 kg en 70 rollos'),
 ('2026-12-11 17:30:00', 37, 4, 48.0, 'Detenido: remalladora 4 en mantenimiento'),
 ('2026-12-11 18:00:00', 27, 6, 98, 'Empaque completo: 333 cajas'),
 ('2026-12-12 16:00:00', 43, 2, 30, 'Teñido aprobado, Delta E 0.4'),
 ('2026-12-12 17:15:00', 38, 4, 55.0, 'Costura al 40 %'),
 ('2026-12-12 17:15:00', 45, 2, 20.0, 'En teñido, lote 2 de 4'),
 ('2026-12-12 18:00:00', 31, 5, 85, 'Planchado y etiquetado completo'),
 ('2026-12-13 09:00:00', 47, 1, 5.0, 'Hilado asignado, inicia tejido'),
 ('2026-12-13 11:00:00', 50, 1, 0, 'Programado: inicia tejido el 18/12, hilado reservado'),
 ('2026-12-13 11:15:00', 48, 1, 0, 'Programado: inicia tejido el 15/12, hilado reservado'),
 ('2026-12-13 11:30:00', 49, 1, 0, 'Programado: inicia tejido el 16/12, hilado reservado'),
 ('2026-12-13 16:30:00', 29, 9, 92, 'Inspección AQL 2.5 aprobada'),
 ('2026-12-13 17:00:00', 28, 9, 90.25, 'Control de Calidad: 75 % del lote'),
 ('2026-12-13 17:00:00', 34, 4, 60.67, 'Costura: 53 % del lote'),
 ('2026-12-13 17:00:00', 36, 4, 56.67, 'Costura: 33 % del lote'),
 ('2026-12-13 17:15:00', 39, 4, 56.67, 'Costura: 46 % del lote'),
 ('2026-12-13 17:15:00', 41, 8, 48.0, 'Estampado y Bordado: 60 % del lote'),
 ('2026-12-13 17:30:00', 32, 5, 80.0, 'Acabados: 66 % del lote'),
 ('2026-12-13 17:30:00', 43, 3, 36.0, 'Corte: 40 % del lote'),
 ('2026-12-13 17:45:00', 29, 6, 93.5, 'Empaque: 25 % del lote'),
 ('2026-12-13 17:45:00', 31, 9, 88.5, 'Control de Calidad: 50 % del lote'),
 ('2026-12-13 17:45:00', 33, 4, 64.67, 'Costura: 73 % del lote'),
 ('2026-12-13 17:45:00', 44, 2, 27.86, 'Tintorería: 85 % del lote'),
 ('2026-12-13 17:45:00', 46, 2, 21.43, 'Tintorería: 42 % del lote'),
 ('2026-12-13 22:15:00', 26, 6, 98, 'Empaque completo: 266 cajas'),
 ('2026-12-14 07:00:00', 27, 10, 100, 'Despachado: contenedor precinto PE109984'),
 ('2026-12-14 07:00:00', 42, 3, 45, 'Corte completo: 200 paquetes habilitados');

INSERT INTO tipo_incidencia (nombre, descripcion, criticidad, id_rol) VALUES
 ('Falla de máquina', 'Máquina detenida o con funcionamiento anormal', 'ALTA', 9),
 ('Diferencia de tono', 'Color fuera del estándar aprobado', 'MEDIA', 2),
 ('Falta de material', 'Insumo o tela no disponible para continuar', 'MEDIA', 7),
 ('Defecto de calidad', 'Prenda o pieza con defecto recurrente', 'MEDIA', 8),
 ('Riesgo de seguridad', 'Condición o acto inseguro en planta', 'CRITICA', 10),
 ('Retraso de pedido', 'Pedido en riesgo de no cumplir la fecha', 'ALTA', 7),
 ('Hilado con título fuera de rango', 'Lote de hilado no cumple el título de la ficha', 'MEDIA', 11),
 ('Hilado húmedo o contaminado', 'Conos con humedad, manchas o fibras extrañas', 'MEDIA', 11),
 ('Diferencia de inventario de hilado', 'Kardex no coincide con el físico', 'BAJA', 11),
 ('Agujeros en tejido', 'Agujeros o carreras repetidas en el rollo', 'MEDIA', 1),
 ('Gramaje fuera de ficha', 'Peso por m² fuera de la tolerancia', 'MEDIA', 1),
 ('Rotura frecuente de hilo', 'El hilo se rompe más de 5 veces por hora', 'BAJA', 15),
 ('Barrado en tejido', 'Franjas visibles por mezcla de lotes', 'ALTA', 1),
 ('Manchas de aceite en tejido', 'Manchas por lubricación de la máquina', 'MEDIA', 41),
 ('Receta no disponible', 'La orden no tiene receta aprobada por laboratorio', 'MEDIA', 40),
 ('Teñido disparejo', 'Variación de tono dentro del mismo lote', 'ALTA', 2),
 ('Encogimiento fuera de rango', 'Encogimiento mayor al 5 % tras rameado', 'MEDIA', 2),
 ('Fuga en máquina de teñido', 'Fuga de agua caliente o vapor en la máquina', 'CRITICA', 9),
 ('Derrame de producto químico', 'Derrame de colorante, álcali o auxiliar', 'CRITICA', 10),
 ('Ancho de tela insuficiente', 'El ancho útil no permite el trazo aprobado', 'MEDIA', 3),
 ('Trazo no aprobado', 'No hay trazo aprobado para la orden', 'MEDIA', 44),
 ('Piezas mal cortadas', 'Piezas fuera de la medida del molde', 'MEDIA', 3),
 ('Cuchilla sin filo', 'Cortadora con cuchilla dañada o sin filo', 'BAJA', 41),
 ('Paquetes incompletos', 'Faltan piezas en el paquete habilitado', 'BAJA', 21),
 ('Estampado agrietado', 'Tinta se agrieta al estirar la prenda', 'MEDIA', 12),
 ('Diseño no aprobado', 'No hay arte aprobado por el cliente', 'MEDIA', 44),
 ('Bordado desalineado', 'Logo fuera de la posición indicada', 'BAJA', 12),
 ('Horno de curado fuera de temperatura', 'El horno no alcanza la temperatura de curado', 'ALTA', 42),
 ('Puntada saltada', 'Costura con puntadas saltadas o flojas', 'MEDIA', 26),
 ('Falta de avíos', 'No hay hilos, etiquetas o cintas para coser', 'MEDIA', 7),
 ('Cuello asimétrico', 'Cuello con caída o asimetría', 'BAJA', 27),
 ('Cuello de botella en línea', 'Una operación acumula paquetes', 'BAJA', 4),
 ('Aguja rota en prenda', 'Fragmento de aguja no ubicado', 'CRITICA', 8),
 ('Medidas fuera de tolerancia', 'Prenda terminada fuera de tabla de medidas', 'MEDIA', 8),
 ('Lote rechazado en AQL', 'El lote supera el número de defectos permitido', 'ALTA', 8),
 ('Etiqueta equivocada', 'Talla o composición no coincide con la prenda', 'MEDIA', 5),
 ('Marca de plancha', 'Brillo o marca por exceso de temperatura', 'BAJA', 29),
 ('Mancha persistente', 'Mancha que no sale con quitamanchas', 'MEDIA', 5),
 ('Caja mal rotulada', 'Rótulo no coincide con el contenido', 'MEDIA', 6),
 ('Falta de cajas o bolsas', 'Material de empaque insuficiente', 'MEDIA', 7),
 ('Packing list con diferencias', 'Cantidades del packing no cuadran', 'ALTA', 13),
 ('Contenedor en mal estado', 'Contenedor húmedo, sucio o con daños', 'ALTA', 46),
 ('Retraso del transportista', 'El camión no llega a la hora programada', 'MEDIA', 46),
 ('Corte de energía', 'Corte eléctrico en una o más áreas', 'ALTA', 42),
 ('Accidente de trabajo', 'Trabajador lesionado durante la jornada', 'CRITICA', 45),
 ('Falta de EPP', 'No hay equipo de protección disponible', 'MEDIA', 10),
 ('Falla del sistema o la app', 'La app o el sistema no responde', 'BAJA', 49),
 ('Consulta de personal', 'Turnos, permisos o asuntos de personal', 'BAJA', 48),
 ('Orden sin programación', 'La orden llegó al área sin estar en el programa semanal', 'MEDIA', 44),
 ('Conato de incendio', 'Fuego controlado o humo en una máquina o tablero', 'CRITICA', 50);

INSERT INTO incidencia (registrada_en, id_usuario, id_tipo, id_pedido, descripcion, estado) VALUES
 ('2026-09-16 11:55:00', 5, 44, 14, 'Corte eléctrico en una o más áreas (pedido PED-2026-0074)', 'CERRADA'),
 ('2026-09-18 15:00:00', 8, 3, 13, 'No llega tela del lote L7595 para continuar (pedido PED-2026-0073)', 'CERRADA'),
 ('2026-09-18 17:55:00', 45, 20, 11, 'El ancho útil no permite el trazo aprobado (pedido PED-2026-0071)', 'CERRADA'),
 ('2026-09-20 20:40:00', 10, 25, NULL, 'Tinta se agrieta al estirar la prenda.', 'CERRADA'),
 ('2026-09-21 08:25:00', 12, 4, 6, 'Se repite el mismo defecto en el lote L6831 (pedido PED-2026-0066)', 'CERRADA'),
 ('2026-09-22 17:10:00', 25, 30, 7, 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0067)', 'CERRADA'),
 ('2026-09-23 08:00:00', 14, 38, 4, 'Mancha que no sale con quitamanchas (pedido PED-2026-0064)', 'CERRADA'),
 ('2026-09-24 13:10:00', 39, 3, 5, 'No llega tela del lote L3829 para continuar (pedido PED-2026-0065)', 'CERRADA'),
 ('2026-09-26 19:40:00', 28, 40, 3, 'Material de empaque insuficiente (pedido PED-2026-0063)', 'CERRADA'),
 ('2026-09-27 15:40:00', 29, 44, 2, 'Corte eléctrico en una o más áreas (pedido PED-2026-0062)', 'CERRADA'),
 ('2026-10-01 20:25:00', 30, 7, 18, 'Lote de hilado no cumple el título de la ficha (pedido PED-2026-0078)', 'CERRADA'),
 ('2026-10-10 09:10:00', 21, 24, 17, 'Faltan piezas en el paquete habilitado (pedido PED-2026-0077)', 'CERRADA'),
 ('2026-10-10 11:25:00', 19, 13, 23, 'Franjas visibles por mezcla de lotes (pedido PED-2026-0083)', 'CERRADA'),
 ('2026-10-10 20:10:00', 44, 17, 20, 'Encogimiento mayor al 5 % tras rameado (pedido PED-2026-0080)', 'CERRADA'),
 ('2026-10-13 16:40:00', 34, 4, 16, 'Se repite el mismo defecto en el lote L6058 (pedido PED-2026-0076)', 'CERRADA'),
 ('2026-10-17 20:25:00', 2, 3, 16, 'No llega tela del lote L5491 para continuar (pedido PED-2026-0076)', 'CERRADA'),
 ('2026-10-18 20:40:00', 23, 30, 19, 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0079)', 'CERRADA'),
 ('2026-10-21 21:55:00', 50, 38, 12, 'Mancha que no sale con quitamanchas (pedido PED-2026-0072)', 'CERRADA'),
 ('2026-10-22 13:00:00', 15, 48, NULL, 'Turnos, permisos o asuntos de personal.', 'CERRADA'),
 ('2026-10-23 08:00:00', 28, 39, NULL, 'Rótulo no coincide con el contenido.', 'CERRADA'),
 ('2026-10-25 10:25:00', 18, 9, NULL, 'Kardex no coincide con el físico.', 'CERRADA'),
 ('2026-10-25 10:25:00', 29, 43, NULL, 'El camión no llega a la hora programada.', 'CERRADA'),
 ('2026-10-25 21:10:00', 31, 14, 26, 'Manchas por lubricación de la máquina (pedido PED-2026-0086)', 'CERRADA'),
 ('2026-10-27 15:00:00', 32, 18, 25, 'Fuga de agua caliente o vapor en la máquina (pedido PED-2026-0085)', 'CERRADA'),
 ('2026-10-30 13:00:00', 45, 22, 24, 'Piezas fuera de la medida del molde (pedido PED-2026-0084)', 'CERRADA'),
 ('2026-11-06 13:55:00', 22, 26, 24, 'No hay arte aprobado por el cliente (pedido PED-2026-0084)', 'CERRADA'),
 ('2026-11-07 07:00:00', 49, 29, 25, 'Costura con puntadas saltadas o flojas (pedido PED-2026-0085)', 'CERRADA'),
 ('2026-11-08 07:00:00', 13, 5, 23, 'Cable expuesto cerca de la máquina 21 (pedido PED-2026-0083)', 'CERRADA'),
 ('2026-11-09 16:00:00', 50, 1, 18, 'Máquina 25 se detuvo y no reinicia (pedido PED-2026-0078)', 'CERRADA'),
 ('2026-11-15 14:10:00', 15, 4, 21, 'Se repite el mismo defecto en el lote L3553 (pedido PED-2026-0081)', 'CERRADA'),
 ('2026-11-16 07:10:00', 28, 40, 18, 'Material de empaque insuficiente (pedido PED-2026-0078)', 'CERRADA'),
 ('2026-11-17 14:40:00', 41, 41, 19, 'Cantidades del packing no cuadran (pedido PED-2026-0079)', 'CERRADA'),
 ('2026-11-17 21:40:00', 42, 9, NULL, 'Kardex no coincide con el físico.', 'CERRADA'),
 ('2026-11-20 11:40:00', 5, 4, 35, 'Se repite el mismo defecto en el lote L2722 (pedido PED-2026-0106)', 'CERRADA'),
 ('2026-11-23 07:00:00', 9, 20, 32, 'El ancho útil no permite el trazo aprobado (pedido PED-2026-0091)', 'CERRADA'),
 ('2026-11-23 07:10:00', 20, 17, 35, 'Encogimiento mayor al 5 % tras rameado (pedido PED-2026-0106)', 'CERRADA'),
 ('2026-11-27 07:00:00', 10, 44, NULL, 'Corte eléctrico en una o más áreas.', 'CERRADA'),
 ('2026-12-01 10:20:00', 32, 2, 40, 'Tono fuera de estándar en tela del pedido; se envía a reproceso', 'CERRADA'),
 ('2026-12-02 19:40:00', 37, 33, 29, 'Fragmento de aguja no ubicado (pedido PED-2026-0089)', 'CERRADA'),
 ('2026-12-04 08:10:00', 26, 37, 30, 'Brillo o marca por exceso de temperatura (pedido PED-2026-0104)', 'EN_ATENCION'),
 ('2026-12-04 12:25:00', 23, 30, 32, 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0091)', 'EN_ATENCION'),
 ('2026-12-07 18:00:00', 27, 4, 27, 'Se repite el mismo defecto en el lote L9375 (pedido PED-2026-0087)', 'EN_ATENCION'),
 ('2026-12-09 11:05:00', 9, 3, 40, 'Corte detenido: falta tela del lote en reproceso de tono', 'EN_ATENCION'),
 ('2026-12-10 16:55:00', 41, 42, NULL, 'Contenedor húmedo, sucio o con daños.', 'EN_ATENCION'),
 ('2026-12-10 20:25:00', 28, 40, 27, 'Material de empaque insuficiente (pedido PED-2026-0087)', 'EN_ATENCION'),
 ('2026-12-11 08:10:00', 30, 7, 46, 'Lote de hilado no cumple el título de la ficha (pedido PED-2026-0100)', 'DERIVADA'),
 ('2026-12-11 14:00:00', 7, 13, 46, 'Franjas visibles por mezcla de lotes (pedido PED-2026-0100)', 'DERIVADA'),
 ('2026-12-11 15:40:00', 35, 1, 37, 'Remalladora 4 salta puntada y se detuvo; línea parada', 'EN_ATENCION'),
 ('2026-12-12 12:55:00', 8, 48, NULL, 'Turnos, permisos o asuntos de personal.', 'DERIVADA'),
 ('2026-12-13 09:15:00', 36, 6, 37, 'Pedido detenido por máquina; riesgo para la fecha de entrega', 'DERIVADA');

INSERT INTO consulta (realizada_en, id_usuario, tipo, texto, respondida, id_procedimiento, id_pedido, id_rol_derivado) VALUES
 ('2026-09-16 11:55:00', 5, 'INCIDENCIA', 'Corte eléctrico en una o más áreas (pedido PED-2026-0074)', TRUE, NULL, 14, 42),
 ('2026-09-18 15:00:00', 8, 'INCIDENCIA', 'No llega tela del lote L7595 para continuar (pedido PED-2026-0073)', TRUE, NULL, 13, 7),
 ('2026-09-18 17:55:00', 45, 'INCIDENCIA', 'El ancho útil no permite el trazo aprobado (pedido PED-2026-0071)', TRUE, NULL, 11, 3),
 ('2026-09-20 20:40:00', 10, 'INCIDENCIA', 'Tinta se agrieta al estirar la prenda.', TRUE, NULL, NULL, 12),
 ('2026-09-21 08:25:00', 12, 'INCIDENCIA', 'Se repite el mismo defecto en el lote L6831 (pedido PED-2026-0066)', TRUE, NULL, 6, 8),
 ('2026-09-22 17:10:00', 25, 'INCIDENCIA', 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0067)', TRUE, NULL, 7, 7),
 ('2026-09-23 08:00:00', 14, 'INCIDENCIA', 'Mancha que no sale con quitamanchas (pedido PED-2026-0064)', TRUE, NULL, 4, 5),
 ('2026-09-24 13:10:00', 39, 'INCIDENCIA', 'No llega tela del lote L3829 para continuar (pedido PED-2026-0065)', TRUE, NULL, 5, 7),
 ('2026-09-26 19:40:00', 28, 'INCIDENCIA', 'Material de empaque insuficiente (pedido PED-2026-0063)', TRUE, NULL, 3, 7),
 ('2026-09-27 15:40:00', 29, 'INCIDENCIA', 'Corte eléctrico en una o más áreas (pedido PED-2026-0062)', TRUE, NULL, 2, 42),
 ('2026-10-01 20:25:00', 30, 'INCIDENCIA', 'Lote de hilado no cumple el título de la ficha (pedido PED-2026-0078)', TRUE, NULL, 18, 11),
 ('2026-10-10 09:10:00', 21, 'INCIDENCIA', 'Faltan piezas en el paquete habilitado (pedido PED-2026-0077)', TRUE, NULL, 17, 21),
 ('2026-10-10 11:25:00', 19, 'INCIDENCIA', 'Franjas visibles por mezcla de lotes (pedido PED-2026-0083)', TRUE, NULL, 23, 1),
 ('2026-10-10 20:10:00', 44, 'INCIDENCIA', 'Encogimiento mayor al 5 % tras rameado (pedido PED-2026-0080)', TRUE, NULL, 20, 2),
 ('2026-10-13 16:40:00', 34, 'INCIDENCIA', 'Se repite el mismo defecto en el lote L6058 (pedido PED-2026-0076)', TRUE, NULL, 16, 8),
 ('2026-10-17 20:25:00', 2, 'INCIDENCIA', 'No llega tela del lote L5491 para continuar (pedido PED-2026-0076)', TRUE, NULL, 16, 7),
 ('2026-10-18 20:40:00', 23, 'INCIDENCIA', 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0079)', TRUE, NULL, 19, 7),
 ('2026-10-21 21:55:00', 50, 'INCIDENCIA', 'Mancha que no sale con quitamanchas (pedido PED-2026-0072)', TRUE, NULL, 12, 5),
 ('2026-10-22 13:00:00', 15, 'INCIDENCIA', 'Turnos, permisos o asuntos de personal.', TRUE, NULL, NULL, 48),
 ('2026-10-23 08:00:00', 28, 'INCIDENCIA', 'Rótulo no coincide con el contenido.', TRUE, NULL, NULL, 6),
 ('2026-10-25 10:25:00', 18, 'INCIDENCIA', 'Kardex no coincide con el físico.', TRUE, NULL, NULL, 11),
 ('2026-10-25 10:25:00', 29, 'INCIDENCIA', 'El camión no llega a la hora programada.', TRUE, NULL, NULL, 46),
 ('2026-10-25 21:10:00', 31, 'INCIDENCIA', 'Manchas por lubricación de la máquina (pedido PED-2026-0086)', TRUE, NULL, 26, 41),
 ('2026-10-27 15:00:00', 32, 'INCIDENCIA', 'Fuga de agua caliente o vapor en la máquina (pedido PED-2026-0085)', TRUE, NULL, 25, 9),
 ('2026-10-30 13:00:00', 45, 'INCIDENCIA', 'Piezas fuera de la medida del molde (pedido PED-2026-0084)', TRUE, NULL, 24, 3),
 ('2026-11-06 13:55:00', 22, 'INCIDENCIA', 'No hay arte aprobado por el cliente (pedido PED-2026-0084)', TRUE, NULL, 24, 44),
 ('2026-11-07 07:00:00', 49, 'INCIDENCIA', 'Costura con puntadas saltadas o flojas (pedido PED-2026-0085)', TRUE, NULL, 25, 26),
 ('2026-11-08 07:00:00', 13, 'INCIDENCIA', 'Cable expuesto cerca de la máquina 21 (pedido PED-2026-0083)', TRUE, NULL, 23, 10),
 ('2026-11-09 16:00:00', 50, 'INCIDENCIA', 'Máquina 25 se detuvo y no reinicia (pedido PED-2026-0078)', TRUE, NULL, 18, 9),
 ('2026-11-11 10:11:00', 3, 'PROCEDIMIENTO', '¿cómo calibro la remalladora?', TRUE, 4, NULL, NULL),
 ('2026-11-11 11:00:00', 22, 'PEDIDO', 'PED-2026-0086', TRUE, NULL, 26, NULL),
 ('2026-11-12 06:10:00', 46, 'PROCEDIMIENTO', '¿cómo hago bordado de logo en máquina computarizada?', TRUE, 26, NULL, NULL),
 ('2026-11-12 22:08:00', 8, 'PROCEDIMIENTO', '¿dónde recojo mi uniforme nuevo?', FALSE, NULL, NULL, 2),
 ('2026-11-13 09:14:00', 4, 'PROCEDIMIENTO', '¿cómo hago reporte de accidente o incidente?', TRUE, 50, NULL, NULL),
 ('2026-11-13 09:34:00', 9, 'PEDIDO', 'PED-2026-0088', TRUE, NULL, 28, NULL),
 ('2026-11-13 19:12:00', 47, 'PROCEDIMIENTO', '¿cómo hago uso de equipos de protección personal?', TRUE, 47, NULL, NULL),
 ('2026-11-14 07:12:00', 15, 'PEDIDO', 'PED-2026-010', FALSE, NULL, NULL, 7),
 ('2026-11-14 12:55:00', 46, 'PROCEDIMIENTO', '¿cómo hago estampado con tinta plastisol?', TRUE, 25, NULL, NULL),
 ('2026-11-15 14:10:00', 15, 'INCIDENCIA', 'Se repite el mismo defecto en el lote L3553 (pedido PED-2026-0081)', TRUE, NULL, 21, 8),
 ('2026-11-16 07:10:00', 28, 'INCIDENCIA', 'Material de empaque insuficiente (pedido PED-2026-0078)', TRUE, NULL, 18, 7),
 ('2026-11-16 11:06:00', 15, 'PEDIDO', 'PED-2026-0081', TRUE, NULL, 21, NULL),
 ('2026-11-16 16:16:00', 19, 'PROCEDIMIENTO', '¿cómo hago control de densidad y gramaje del tejido?', TRUE, 12, NULL, NULL),
 ('2026-11-16 17:53:00', 21, 'PEDIDO', 'PED-2026-0104', TRUE, NULL, 30, NULL),
 ('2026-11-16 18:40:00', 34, 'PROCEDIMIENTO', '¿cómo hago estampado con tinta plastisol?', TRUE, 25, NULL, NULL),
 ('2026-11-17 08:17:00', 21, 'PROCEDIMIENTO', '¿cuándo pagan la gratificación?', FALSE, NULL, NULL, 3),
 ('2026-11-17 11:48:00', 28, 'PROCEDIMIENTO', '¿cómo hago rotulado de cajas de exportación?', TRUE, 40, NULL, NULL),
 ('2026-11-17 14:40:00', 41, 'INCIDENCIA', 'Cantidades del packing no cuadran (pedido PED-2026-0079)', TRUE, NULL, 19, 13),
 ('2026-11-17 20:58:00', 8, 'PEDIDO', 'PED-2026-0092', TRUE, NULL, 33, NULL),
 ('2026-11-17 21:40:00', 42, 'INCIDENCIA', 'Kardex no coincide con el físico.', TRUE, NULL, NULL, 11),
 ('2026-11-17 22:13:00', 12, 'PROCEDIMIENTO', '¿cómo hago control de calidad en línea?', TRUE, 31, NULL, NULL),
 ('2026-11-18 12:34:00', 27, 'PEDIDO', 'PED-2026-9001', FALSE, NULL, NULL, 7),
 ('2026-11-18 14:52:00', 49, 'PROCEDIMIENTO', '¿cómo hago control de calidad en línea?', TRUE, 31, NULL, NULL),
 ('2026-11-18 20:25:00', 8, 'PEDIDO', 'PED-2026-0091', TRUE, NULL, 32, NULL),
 ('2026-11-19 06:47:00', 39, 'PROCEDIMIENTO', '¿cómo hago inspección final por muestreo AQL?', TRUE, 35, NULL, NULL),
 ('2026-11-20 06:23:00', 38, 'PEDIDO', 'PED-2026-0082', TRUE, NULL, 22, NULL),
 ('2026-11-20 11:40:00', 5, 'INCIDENCIA', 'Se repite el mismo defecto en el lote L2722 (pedido PED-2026-0106)', TRUE, NULL, 35, 8),
 ('2026-11-20 22:14:00', 36, 'PROCEDIMIENTO', '¿cómo hago cambio de aguja en máquina recta?', TRUE, 30, NULL, NULL),
 ('2026-11-21 18:37:00', 50, 'PROCEDIMIENTO', '¿cuál es el horario del comedor?', FALSE, NULL, NULL, 5),
 ('2026-11-22 21:33:00', 15, 'PROCEDIMIENTO', '¿cómo hago prueba de encogimiento y revirado?', TRUE, 37, NULL, NULL),
 ('2026-11-22 22:22:00', 27, 'PEDIDO', 'PED-2026-0082', TRUE, NULL, 22, NULL),
 ('2026-11-23 07:00:00', 9, 'INCIDENCIA', 'El ancho útil no permite el trazo aprobado (pedido PED-2026-0091)', TRUE, NULL, 32, 3),
 ('2026-11-23 07:10:00', 20, 'INCIDENCIA', 'Encogimiento mayor al 5 % tras rameado (pedido PED-2026-0106)', TRUE, NULL, 35, 2),
 ('2026-11-23 09:24:00', 11, 'PROCEDIMIENTO', '¿cómo hago uso de equipos de protección personal?', TRUE, 47, NULL, NULL),
 ('2026-11-24 10:21:00', 16, 'PEDIDO', 'PED-2026-010', FALSE, NULL, NULL, 7),
 ('2026-11-24 10:31:00', 46, 'PROCEDIMIENTO', '¿cómo hago estampado con tinta plastisol?', TRUE, 25, NULL, NULL),
 ('2026-11-27 07:00:00', 10, 'INCIDENCIA', 'Corte eléctrico en una o más áreas.', TRUE, NULL, NULL, 42),
 ('2026-11-27 13:15:00', 1, 'PEDIDO', 'PED-2026-0095', TRUE, NULL, 39, NULL),
 ('2026-11-28 10:25:00', 27, 'PROCEDIMIENTO', '¿cómo hago prueba de encogimiento y revirado?', TRUE, 37, NULL, NULL),
 ('2026-11-28 18:55:00', 23, 'PEDIDO', 'PED-2026-0090', TRUE, NULL, 31, NULL),
 ('2026-11-29 09:20:00', 48, 'PROCEDIMIENTO', '¿cómo calibro la remalladora?', TRUE, 4, NULL, NULL),
 ('2026-11-29 10:40:00', 25, 'PROCEDIMIENTO', '¿cuándo pagan la gratificación?', FALSE, NULL, NULL, 4),
 ('2026-11-30 16:02:00', 19, 'PROCEDIMIENTO', '¿cómo hago corrección de agujeros y carreras?', TRUE, 13, NULL, NULL),
 ('2026-12-01 10:20:00', 32, 'INCIDENCIA', 'Tono fuera de estándar en tela del pedido; se envía a reproceso', TRUE, NULL, 40, 2),
 ('2026-12-01 12:16:00', 22, 'PEDIDO', 'PED-2026-0092', TRUE, NULL, 33, NULL),
 ('2026-12-01 17:02:00', 27, 'PROCEDIMIENTO', '¿cómo hago inspección final por muestreo AQL?', TRUE, 35, NULL, NULL),
 ('2026-12-02 06:10:00', 28, 'PEDIDO', 'PED-2026-010', FALSE, NULL, NULL, 7),
 ('2026-12-02 19:40:00', 37, 'INCIDENCIA', 'Fragmento de aguja no ubicado (pedido PED-2026-0089)', TRUE, NULL, 29, 8),
 ('2026-12-03 07:24:00', 46, 'PROCEDIMIENTO', '¿cómo hago estampado con tinta plastisol?', TRUE, 25, NULL, NULL),
 ('2026-12-03 08:26:00', 32, 'PEDIDO', 'PED-2026-0097', TRUE, NULL, 42, NULL),
 ('2026-12-03 09:03:00', 35, 'PROCEDIMIENTO', '¿cómo calibro la remalladora?', TRUE, 4, NULL, NULL),
 ('2026-12-03 19:46:00', 16, 'PEDIDO', 'PED-2026-0083', TRUE, NULL, 23, NULL),
 ('2026-12-04 08:10:00', 26, 'INCIDENCIA', 'Brillo o marca por exceso de temperatura (pedido PED-2026-0104)', TRUE, NULL, 30, 29),
 ('2026-12-04 12:25:00', 23, 'INCIDENCIA', 'No hay hilos, etiquetas o cintas para coser (pedido PED-2026-0091)', TRUE, NULL, 32, 7),
 ('2026-12-05 07:29:00', 36, 'PROCEDIMIENTO', '¿cómo hago cambio de aguja en máquina recta?', TRUE, 30, NULL, NULL),
 ('2026-12-05 18:38:00', 9, 'PROCEDIMIENTO', '¿cuál es el horario del comedor?', FALSE, NULL, NULL, 3),
 ('2026-12-06 06:49:00', 46, 'PROCEDIMIENTO', '¿cómo hago estampado con tinta plastisol?', TRUE, 25, NULL, NULL),
 ('2026-12-07 18:00:00', 27, 'INCIDENCIA', 'Se repite el mismo defecto en el lote L9375 (pedido PED-2026-0087)', TRUE, NULL, 27, 8),
 ('2026-12-09 06:50:00', 26, 'PEDIDO', 'PED-2026-0090', TRUE, NULL, 31, NULL),
 ('2026-12-09 11:05:00', 9, 'INCIDENCIA', 'Corte detenido: falta tela del lote en reproceso de tono', TRUE, NULL, 40, 7),
 ('2026-12-10 08:41:00', 1, 'PROCEDIMIENTO', '¿a qué temperatura cargo el baño de teñido?', TRUE, 1, NULL, NULL),
 ('2026-12-10 16:55:00', 41, 'INCIDENCIA', 'Contenedor húmedo, sucio o con daños.', TRUE, NULL, NULL, 46),
 ('2026-12-10 20:25:00', 28, 'INCIDENCIA', 'Material de empaque insuficiente (pedido PED-2026-0087)', TRUE, NULL, 27, 7),
 ('2026-12-11 08:10:00', 30, 'INCIDENCIA', 'Lote de hilado no cumple el título de la ficha (pedido PED-2026-0100)', TRUE, NULL, 46, 11),
 ('2026-12-11 08:46:00', 43, 'PEDIDO', 'PED-2026-010', FALSE, NULL, NULL, 7),
 ('2026-12-11 14:00:00', 7, 'INCIDENCIA', 'Franjas visibles por mezcla de lotes (pedido PED-2026-0100)', TRUE, NULL, 46, 1),
 ('2026-12-11 15:40:00', 35, 'INCIDENCIA', 'Remalladora 4 salta puntada y se detuvo; línea parada', TRUE, NULL, 37, 9),
 ('2026-12-12 12:55:00', 8, 'INCIDENCIA', 'Turnos, permisos o asuntos de personal.', TRUE, NULL, NULL, 48),
 ('2026-12-13 09:15:00', 36, 'INCIDENCIA', 'Pedido detenido por máquina; riesgo para la fecha de entrega', TRUE, NULL, 37, 7),
 ('2026-12-13 10:45:00', 39, 'PROCEDIMIENTO', '¿cómo hago inspección final por muestreo AQL?', TRUE, 35, NULL, NULL),
 ('2026-12-13 20:00:00', 7, 'PEDIDO', 'PED-2026-0103', TRUE, NULL, 47, NULL);

INSERT INTO acceso_app (fecha, id_usuario, codigo_leido, metodo, resultado) VALUES
 ('2026-12-08 06:05:00', 43, 'TDV-000134', 'MANUAL', 'ACEPTADO'),
 ('2026-12-08 06:44:00', 26, 'TDV-000206', 'LECTOR', 'ACEPTADO'),
 ('2026-12-08 06:54:00', 31, 'TDV-000207', 'MANUAL', 'ACEPTADO'),
 ('2026-12-08 07:10:00', 43, 'TDV-000134', 'LECTOR', 'ACEPTADO'),
 ('2026-12-08 07:54:00', 1, 'TDV-000101', 'MANUAL', 'ACEPTADO'),
 ('2026-12-08 14:11:00', 33, 'TDV-000126', 'LECTOR', 'ACEPTADO'),
 ('2026-12-08 14:27:00', 26, 'TDV-000206', 'CAMARA', 'ACEPTADO'),
 ('2026-12-08 14:54:00', NULL, 'TDV-00O1O2', 'CAMARA', 'RECHAZADO'),
 ('2026-12-08 22:09:00', 42, 'TDV-000133', 'CAMARA', 'ACEPTADO'),
 ('2026-12-09 06:18:00', 6, 'TDV-000104', 'CAMARA', 'ACEPTADO'),
 ('2026-12-09 06:27:00', 47, 'TDV-000137', 'MANUAL', 'ACEPTADO'),
 ('2026-12-09 07:04:00', 36, 'TDV-000208', 'LECTOR', 'ACEPTADO'),
 ('2026-12-09 07:13:00', 11, 'TDV-000203', 'LECTOR', 'ACEPTADO'),
 ('2026-12-09 07:46:00', NULL, 'TDV-00O1O2', 'MANUAL', 'RECHAZADO'),
 ('2026-12-09 07:54:00', 19, 'TDV-000115', 'CAMARA', 'ACEPTADO'),
 ('2026-12-09 15:08:00', 44, 'TDV-000135', 'CAMARA', 'ACEPTADO'),
 ('2026-12-09 15:28:00', 41, 'TDV-000209', 'LECTOR', 'ACEPTADO'),
 ('2026-12-09 15:41:00', 41, 'TDV-000209', 'MANUAL', 'ACEPTADO'),
 ('2026-12-10 06:23:00', 45, 'TDV-000136', 'LECTOR', 'ACEPTADO'),
 ('2026-12-10 07:29:00', 6, 'TDV-000104', 'LECTOR', 'ACEPTADO'),
 ('2026-12-10 07:39:00', 12, 'TDV-000109', 'LECTOR', 'ACEPTADO'),
 ('2026-12-10 07:40:00', 50, 'TDV-000140', 'CAMARA', 'ACEPTADO'),
 ('2026-12-10 15:18:00', 11, 'TDV-000203', 'CAMARA', 'ACEPTADO'),
 ('2026-12-10 15:20:00', 33, 'TDV-000126', 'LECTOR', 'ACEPTADO'),
 ('2026-12-10 22:12:00', 8, 'TDV-000106', 'LECTOR', 'ACEPTADO'),
 ('2026-12-10 22:17:00', 50, 'TDV-000140', 'MANUAL', 'ACEPTADO'),
 ('2026-12-10 22:26:00', 39, 'TDV-000131', 'LECTOR', 'ACEPTADO'),
 ('2026-12-11 06:18:00', 25, 'TDV-000120', 'CAMARA', 'ACEPTADO'),
 ('2026-12-11 07:18:00', 21, 'TDV-000205', 'LECTOR', 'ACEPTADO'),
 ('2026-12-11 14:20:00', 1, 'TDV-000101', 'LECTOR', 'ACEPTADO'),
 ('2026-12-11 14:47:00', 3, 'TDV-000201', 'LECTOR', 'ACEPTADO'),
 ('2026-12-11 14:53:00', 43, 'TDV-000134', 'CAMARA', 'ACEPTADO'),
 ('2026-12-11 15:02:00', 38, 'TDV-000130', 'MANUAL', 'ACEPTADO'),
 ('2026-12-11 15:06:00', 33, 'TDV-000126', 'MANUAL', 'ACEPTADO'),
 ('2026-12-11 15:40:00', 18, 'TDV-000114', 'CAMARA', 'ACEPTADO'),
 ('2026-12-11 15:55:00', NULL, 'TDV-999999', 'MANUAL', 'RECHAZADO'),
 ('2026-12-12 06:03:00', 8, 'TDV-000106', 'CAMARA', 'ACEPTADO'),
 ('2026-12-12 06:07:00', 14, 'TDV-000111', 'LECTOR', 'ACEPTADO'),
 ('2026-12-12 06:16:00', 46, 'TDV-000210', 'LECTOR', 'ACEPTADO'),
 ('2026-12-12 06:51:00', 25, 'TDV-000120', 'MANUAL', 'ACEPTADO'),
 ('2026-12-12 06:57:00', 19, 'TDV-000115', 'LECTOR', 'ACEPTADO'),
 ('2026-12-12 14:16:00', 20, 'TDV-000116', 'MANUAL', 'ACEPTADO'),
 ('2026-12-12 22:26:00', 5, 'TDV-000103', 'LECTOR', 'ACEPTADO'),
 ('2026-12-12 22:45:00', 13, 'TDV-000110', 'MANUAL', 'ACEPTADO'),
 ('2026-12-12 22:46:00', NULL, 'TDV-999999', 'MANUAL', 'RECHAZADO'),
 ('2026-12-13 06:03:00', 45, 'TDV-000136', 'LECTOR', 'ACEPTADO'),
 ('2026-12-13 06:23:00', 7, 'TDV-000105', 'CAMARA', 'ACEPTADO'),
 ('2026-12-13 14:18:00', 38, 'TDV-000130', 'LECTOR', 'ACEPTADO'),
 ('2026-12-13 15:22:00', 50, 'TDV-000140', 'LECTOR', 'ACEPTADO'),
 ('2026-12-13 22:40:00', 43, 'TDV-000134', 'LECTOR', 'ACEPTADO');

UPDATE area SET es_productiva=FALSE WHERE id_area IN (11,12);
-- Nuevas identidades ficticias (supervisores para las áreas sin cobertura y perfiles globales).
INSERT INTO usuario_app(codigo_fotocheck,email,nombre,perfil,id_area) VALUES
 ('TDV-000211','supervisor.almacen@tdv.demo','Supervisor Almacén','SUPERVISOR',7),
 ('TDV-000212','supervisor.calidad@tdv.demo','Supervisor Calidad','SUPERVISOR',9),
 ('TDV-000213','supervisor.tintoreria@tdv.demo','Supervisor Tintorería','SUPERVISOR',2),
 ('TDV-000214','supervisor.mantenimiento@tdv.demo','Supervisor Mantenimiento','SUPERVISOR',11),
 ('TDV-000301','plan.1@tdv.demo','Analista Planeamiento 1','PLANEAMIENTO',12),
 ('TDV-000302','plan.2@tdv.demo','Analista Planeamiento 2','PLANEAMIENTO',12),
 ('TDV-000303','plan.3@tdv.demo','Analista Planeamiento 3','PLANEAMIENTO',12),
 ('TDV-000001','admin@tdv.demo','Administrador TDV','ADMINISTRADOR',NULL),
 ('TDV-000215',NULL,'Supervisor Tejeduría 2','SUPERVISOR',1),
 ('TDV-000216',NULL,'Supervisor Tintorería 2','SUPERVISOR',2),
 ('TDV-000217',NULL,'Supervisor Acabados 2','SUPERVISOR',5),
 ('TDV-000218',NULL,'Supervisor Empaque 2','SUPERVISOR',6),
 ('TDV-000219',NULL,'Supervisor Almacén 2','SUPERVISOR',7),
 ('TDV-000220',NULL,'Supervisor Estampado 2','SUPERVISOR',8),
 ('TDV-000221',NULL,'Supervisor Calidad 2','SUPERVISOR',9),
 ('TDV-000222',NULL,'Supervisor Despacho 2','SUPERVISOR',10),
 ('TDV-000141',NULL,'Operario Empaque 2','OPERARIO',6);

-- Credenciales sintéticas: scrypt N=16384, r=8, p=1, longitud=64 bytes.
-- Node.js: crypto.scrypt(clave, Buffer.from(salt,'hex'),64,...).
-- Contraseñas iniciales de demostración: TDV2026!Demo (personal), TDV-Admin!2026 (admin).
-- No reutilizarlas fuera del entorno local; el backend debe exigir su cambio.
INSERT INTO credencial_app(id_usuario,salt,hash_clave)
SELECT id_usuario,'db3d5d2dae6640d0ca006838aa624be3','f10bb0da9f87f22eea34d5b9e102df18bbb1ec362d3ede2618cf0720ba81305b71de6ce4a9edaa3f97b66e961900d729075d43ebfc522b688ab4e8e592337c15' FROM usuario_app WHERE codigo_fotocheck='TDV-000101'
UNION ALL
SELECT id_usuario,'1378113f16022a68bbf3e46cab7f834a','ba96bbd5f719abe8013882f7a486207625e006f5ad7b17d962ed26d08c9dc2e0a46a1b8b5f16d8ad95b6d02109387bd269d1db2649345b863ee9509b339be40f' FROM usuario_app WHERE codigo_fotocheck='TDV-000102'
UNION ALL
SELECT id_usuario,'07ce082be13ed2f2cb278036a520040c','1f35fe9046fbb926af3d83b1b71524f6375a2c557dd3d8b021c73da77877fc2e02e69a3498900b3a21875aaafc2c9f42ed2632f94f5ed0ea2b152b6439569d01' FROM usuario_app WHERE codigo_fotocheck='TDV-000201'
UNION ALL
SELECT id_usuario,'66be916b5c1a47263d399038482f1dd4','973bde5ef1b56f952ee9479e833a355b3491edb250ba34dfdc75e21522bff458ff509281ec2183fb29754db6c894baa9163c86598b998685b0c6bd922c124a3d' FROM usuario_app WHERE codigo_fotocheck='TDV-000202'
UNION ALL
SELECT id_usuario,'7388c831be76a5a1c5edaad08187e5e4','974032cf07864f2f8b9539d9147f999ce5a5e170faa28b43e5d885cc9429ea8535dd1624ba3f4d1b7903af45159c763559e7f05ec2dcceb34a48b38eb39079ba' FROM usuario_app WHERE codigo_fotocheck='TDV-000103'
UNION ALL
SELECT id_usuario,'0d8401902a020bb8e2126b938deed419','0e685844c874c21a5097d9e45698903e72df17a3423a0611be6cdb3023f47502f165d9dd132ebf2290a914c6d77bf4be0d556de9aae6b2bf8fbac3555ff86956' FROM usuario_app WHERE codigo_fotocheck='TDV-000104'
UNION ALL
SELECT id_usuario,'80789de1eb7f2d2fc5a55b4824475444','91ac343a8304f458efc850f7b14e47d0059e8a5aa34bcd23b5efcacb736b6422969af44a25c87f91b8953414237b6b6e7455b1be5ba9329b8815bb445688b52a' FROM usuario_app WHERE codigo_fotocheck='TDV-000105'
UNION ALL
SELECT id_usuario,'48f974c0df2ffa142dae3843444aef48','362a90b44e1d1ac9ee99b512bfa50b5eed390a7b5aa3427ccb6efe37f7b39e6891519176b81294054af595b18515f910fb752cff194782dee29d06e7b746cd86' FROM usuario_app WHERE codigo_fotocheck='TDV-000106'
UNION ALL
SELECT id_usuario,'e4ed88f77dc213acdbfe4405ba0797fd','90456ff7f978bf58f29d160cbe46e26f8a39fbdd4ea2b9acf2db1507691b6bab7475cc2b9f04a76e87f0a2bde1e5a52b79c007f93dc8fd8c6ab190c41211b404' FROM usuario_app WHERE codigo_fotocheck='TDV-000107'
UNION ALL
SELECT id_usuario,'03c763b95862ba0be838c3569725fc4b','7df6d43ec3fb78324f695b3bfe67528b2417a6e2eb30d531de2d4260eafaece68850b371da863869fa18b8136e5a6946ae1be6c5a9a594cff5e9a36bb3eb3737' FROM usuario_app WHERE codigo_fotocheck='TDV-000108'
UNION ALL
SELECT id_usuario,'a05dc7f72ae204df2877a838e39517a8','668e28f337db77649343cb1c4750a22fc5ec8b9695f2aa2c3145d4eb6d1417197faa71ad85e0ff27cd81ddeda1f48f628ea00d176f8ffe41ce52f37669a0f631' FROM usuario_app WHERE codigo_fotocheck='TDV-000203'
UNION ALL
SELECT id_usuario,'29ac06254e27a271003db5a849a15024','c7f441ae0c9a18de3c5feb65daece443ecc0c7cd2d4051904108b23a415ca0b34a21d1a48db6cc6a2af74b75e15a2bfd7f03812986f9d293c2122eeffe461d4b' FROM usuario_app WHERE codigo_fotocheck='TDV-000109'
UNION ALL
SELECT id_usuario,'6639757ad3790d1485e8c33de589bcb6','90e8d7be3e258ec8b50461791a70270ae5b03ab8541b846fd9e9df510823dab1546cc48ae164d95ef95e441e00d3b315bccb537e58a5eb23d7b2338613b1ca50' FROM usuario_app WHERE codigo_fotocheck='TDV-000110'
UNION ALL
SELECT id_usuario,'9102266ff09837c5c294d45293e6f8e1','0457d1508d2565fd92d72cd2cd66096f62d13accbc1a5ecf1f9eb49cc9f28a3e312b1482046478cea3141737822a96af08a04effb42c036f502b61f138a04c7b' FROM usuario_app WHERE codigo_fotocheck='TDV-000111'
UNION ALL
SELECT id_usuario,'14442297381911aa1a0551e1a26a47ea','c0661965371d1a295ccfe798c431ba4760d63e04713b11f6752c75af0e638229ac6dca8739e61d5cc617d1361ef808e25ab3b6543a0bfc21a9e8e84313a882bd' FROM usuario_app WHERE codigo_fotocheck='TDV-000112'
UNION ALL
SELECT id_usuario,'d1839038f78e92aaad0c0308241640ac','8ca228dd4ab1ebff317b089b27e812902da7c8abcecde555a3e4d110817c91002337be01bf61b5ec78801a34ff236124c0e63d11ce3105ec16ae8e18aec23075' FROM usuario_app WHERE codigo_fotocheck='TDV-000204'
UNION ALL
SELECT id_usuario,'38984bcfafbebc5c696ace00a6dfe4d4','852d2c4394ef1c0037240ffe1307496ccc920ea34e836ba8f342bef59ca46d6c0db5ac7111432cb455d74e7c18e9463648b68d6a969b6f6952d153f19b1b90ff' FROM usuario_app WHERE codigo_fotocheck='TDV-000113'
UNION ALL
SELECT id_usuario,'cddd4e63abdffbfbdc8a85a095b2c45e','0fed96aea06878dbbd1da4310a286954cec883d48ebab618b725fc502bec2a5c98c1b8b7a40c2a3db60381d9043108cc5011f82b97947b47d4d3c468d3498215' FROM usuario_app WHERE codigo_fotocheck='TDV-000114'
UNION ALL
SELECT id_usuario,'f19a49d888fbffda5958277a4043d9ea','52b9bfbdc02d65cefc7fd6563e917dfd52772bcc17ee9e16c57684bf8df66684a793cb8ac91f2a64333ddc3866363e4993ab97fae02abcd0342a4e5b9277a4e4' FROM usuario_app WHERE codigo_fotocheck='TDV-000115'
UNION ALL
SELECT id_usuario,'7ab205d4f09e1436ffccd8c8260fe20a','7af6acbb6477d0821ac6745d505ed3048f23b7280c03a5db73cbb760a3c323525a7dfe49b20facc95db60f150443b7500c121e599ec0de9e905dc9515ccafe5d' FROM usuario_app WHERE codigo_fotocheck='TDV-000116'
UNION ALL
SELECT id_usuario,'c3825e5082976cd71897ded5131a33b3','061b7df2cabd4ee5a02e52d9fb21781e2583c3bea7590d969434c0d3b0d836d61f61b14ecdf63cefbcd084bd4e8632be8f183c584344c56f81adfa68fef88e49' FROM usuario_app WHERE codigo_fotocheck='TDV-000205'
UNION ALL
SELECT id_usuario,'47fbd42717395922145d24dc4942bd8f','48eb20a555790340eef39634f989fd6c0faedd63452139bdef578240d2443c5787c93f3c518ef31cf9918de322549b718b27dd32eaa8adeaa81b99b0bdb4a265' FROM usuario_app WHERE codigo_fotocheck='TDV-000117'
UNION ALL
SELECT id_usuario,'ec2483f544889526dcb8a698ecda2ecd','1a157748a798264ef43051a8d4962b50fbdcdcde4ea95d1a75666f8c66942c1db18f5e67c7ac835143bebc4c735fcab1243ad49d269604a0ae4b76f84aca57a1' FROM usuario_app WHERE codigo_fotocheck='TDV-000118'
UNION ALL
SELECT id_usuario,'e071520db01cd6b8905f00d0c9a0afdf','ca5ca22a618103d875c492f441186f6797d7db56c9bbe2b84b508b6f6ee2ac8c7c84f6347f0527e057108c677befb531af236a10390c018af3b20ed8f4671e4b' FROM usuario_app WHERE codigo_fotocheck='TDV-000119'
UNION ALL
SELECT id_usuario,'ed56e1b813237501d14a841e7f13dfd8','ae732adce206cc737ff03ce08e18551bdcdf2db97562a5106ba9fe78273705545bdd08504c65a5b022dac74f713d1c7b58c63b7901bb86a09c5a5839df525345' FROM usuario_app WHERE codigo_fotocheck='TDV-000120'
UNION ALL
SELECT id_usuario,'f7c9c7cd463be27ce1a129d108ea5810','63f45fdde21273afac9cee98593b08ef7e9733fbec34e8f7cab329271ce6be0f230b295b5f7ac6d526584a9ea8f57140eb4c9d257db22ab0164eac146a37bb66' FROM usuario_app WHERE codigo_fotocheck='TDV-000206'
UNION ALL
SELECT id_usuario,'8bc3189d31be88c0de649a155b722671','52eccaa212236027f17a1906d68372ba1d52ad93d263791b5bc0297df9680392827621ec8d0864e1c299b151cb8a2d9a98da68da6781bacab72d0e37eab9c974' FROM usuario_app WHERE codigo_fotocheck='TDV-000121'
UNION ALL
SELECT id_usuario,'17e5d702de6e3352e5fd27b101194082','6f8ed38ff96c8ddf7c0c261a9c1b70b7ce49d21527270e5e8916fd8860360bffb38f217d65ad723ec4c4ee6b79a9279982db1453571ddc75137adb1c9fd059ff' FROM usuario_app WHERE codigo_fotocheck='TDV-000122'
UNION ALL
SELECT id_usuario,'6c1e3837d8e4d266e9ec506b25b7501b','e239be6fab1fb11709a2418cfbb8cd5ab42cb080d73c01b1c563e2abdf1e3bb02bf98448dda2826bc59faa0471e9632c467bbd4dcd9abdc427bcdd4636632bcb' FROM usuario_app WHERE codigo_fotocheck='TDV-000123'
UNION ALL
SELECT id_usuario,'d99ecd41e06769442e08c96f3e722450','f09832ea62617e78ddc3cbee1e2e029dfa19115b03170aff4f062f590296b8b5fe7ad03fdbd3448104ac55d4bcadc12d6549395ea7d7e1d212ba5cd5a1a97202' FROM usuario_app WHERE codigo_fotocheck='TDV-000124'
UNION ALL
SELECT id_usuario,'d4deb2ab314df46a4a2d8585044ed885','322c98026563dc3003e289a1dbc158d8446fea91b957c74bccba215c8584820a84a743e648865420128527124ee73c5b36e1180e55c0c0e95687f9515beabbe9' FROM usuario_app WHERE codigo_fotocheck='TDV-000207'
UNION ALL
SELECT id_usuario,'2c99493cfd8c5830b4906e9473d52d1c','aa75e4eb0fd7f2b43a69a2c5cfecaa615edd2aeb4b88838eec31bcafdb2ab5e3350700bc92ef569d7fc813fe0327e1ef425c5c0129ae0623b098a77dc510be83' FROM usuario_app WHERE codigo_fotocheck='TDV-000125'
UNION ALL
SELECT id_usuario,'e9bd027274226c1c275a0fbe12361caa','84bf0f7b4dddd24046a59eddfaae78359200e3f1f6dfdec3c63394116555d04e84aa0ac5de24983f90e92d898af16ec517dd105968dde6cb02c6879719c13b90' FROM usuario_app WHERE codigo_fotocheck='TDV-000126'
UNION ALL
SELECT id_usuario,'8a82d7e4e229f61d06dedaf8f57acb78','863ec0b98bc105256bd7a5388458e4d1117ab67e0eb475ecc443a479f20f441d3712c1ef3ae31d0af24f621741030594cb94848bec4118f1fb19589ad5514cb7' FROM usuario_app WHERE codigo_fotocheck='TDV-000127'
UNION ALL
SELECT id_usuario,'a5bcbf762b087602a220774f6e2c127e','56acd3bc01c9d885fdd2b09237506edb699190a5a7f32cba5cdc40fe18c778a5c7ebb9e557cc867ccc8a5ff09d3353f1caf8c4b382842f13e809f5ff1af0ed8b' FROM usuario_app WHERE codigo_fotocheck='TDV-000128'
UNION ALL
SELECT id_usuario,'89aa79c3e8088164f1ac0f44d021380d','b42c52d3066fcc93e6eca54529c885d9a3f249a87ab7cc1f02af6f119fcb79c1ed0886d7fc3a39a17aa7ab8164f4a5a446af120e0d84c2979c49f8ec5ab85a65' FROM usuario_app WHERE codigo_fotocheck='TDV-000208'
UNION ALL
SELECT id_usuario,'a3688555c393f5d9a803561697e6e3f5','eed2c49c0b7816d4842a97f594b2acd59d1820d7eab0ad1751f43d27feeb88217b63e1e3885652d06163d13e68f2b4e4602ad9b36bff42d362bf033198d5a807' FROM usuario_app WHERE codigo_fotocheck='TDV-000129'
UNION ALL
SELECT id_usuario,'854d95b05c76fcbd64eba3386e5fcbb7','37d5f38b5d0bfdd5900e878ff3e0ad9107697d2cc8d8d208feb7919c658396d8b3f83399e2e81185132cf67b50fa6b6dcff94b5f26398440b0d713d4be34d5c9' FROM usuario_app WHERE codigo_fotocheck='TDV-000130'
UNION ALL
SELECT id_usuario,'a8a07f74ef69ddd886c0a8699f521cce','f9e6da925f1d8d6bbc924df96d1ce614ab9ee6af1f949d602b74161db5427f5dd71149115f656d7256b0a7400218a652e52f607169bad6b9a427234468736ba6' FROM usuario_app WHERE codigo_fotocheck='TDV-000131'
UNION ALL
SELECT id_usuario,'835b2afa3c722df742b99d8bee73f8f1','fb633a447ef70c8708d41bb5daffa16f5ef7743817e7c19e138caa2ffc4aab7fad2a978b4a37de3a23078db3be86f8505f8b4a7f5de919c39d3b5e7752457079' FROM usuario_app WHERE codigo_fotocheck='TDV-000132'
UNION ALL
SELECT id_usuario,'a22d958e64648dabdba116ad2d2a3f20','37293d693166c8f2521186c9183cecdf13bc3c492d1c983443dc5d86d1b2782d1dba574e317b6cb7989a3ac87d9672575fc4dd91914d075c36dfeddbe7352636' FROM usuario_app WHERE codigo_fotocheck='TDV-000209'
UNION ALL
SELECT id_usuario,'3d7396bd638ad3bc98dde70529cc1672','b3b4184bfaac06ba4e673e1bd80d0773a1258ac71677c09908b244b8e81c56161cfb485c944edaeb8dbde2e38800ecf576a061c9a0f9512607873be653ffb7d3' FROM usuario_app WHERE codigo_fotocheck='TDV-000133'
UNION ALL
SELECT id_usuario,'e402674e1b301538ba064e95cc8793ca','4ea38d2c6fbad67f70742d4f70cad3c05d9467f82f89a667501491523c76fd3dbe793f400075c836f94f3fd576eb6771a687eaab14c01184559ecfee94ab6514' FROM usuario_app WHERE codigo_fotocheck='TDV-000134'
UNION ALL
SELECT id_usuario,'fa7192749cc1328238e29fac172dd464','42c4173231ad4cab9b313282a3b9258c5607fe60ae2c1be2dddaa461d2716e8caf4a75a700c944848380113bc964b438cb4da1596ed9e58100d283543415ffd3' FROM usuario_app WHERE codigo_fotocheck='TDV-000135'
UNION ALL
SELECT id_usuario,'e412859ac6fb3f25e52ffb87bf4c2736','f28bf048e1d199d2bc37903bf9417d3b1cb6bf63a3e13afebdd5597d8281c7686c3d0fb615112c9cf1ff5d38f911f8d1a5818213ffbfc1dd87b98c0ffff43d89' FROM usuario_app WHERE codigo_fotocheck='TDV-000136'
UNION ALL
SELECT id_usuario,'862d8055e34341f40ee466ee547e107c','adcc7c6aa9577924690714a3d2b58ec7c8204d50934222139d14b6d58320e8be352aa6389be72bfce2efc9d84583ec266bf90d5988bf943429bbdea1d9956fc4' FROM usuario_app WHERE codigo_fotocheck='TDV-000210'
UNION ALL
SELECT id_usuario,'8ad6f6374c9dd52f2fe0310ae6ec1d57','12ea5cd4ef661594067c827ea2e0c4f2eac007b21caafc5de8ca0246679ccb20ac851e87851b8dc65dbd3b7a524e9befe7c59e5eebcb34801e40d63656d92611' FROM usuario_app WHERE codigo_fotocheck='TDV-000137'
UNION ALL
SELECT id_usuario,'107efc4767e1269e40ae5fd50dc68128','53de403ebb3a6bdf17da51c11d2956efa63454857cd9e5cdf39c8db5b1359f167c50cb777a23e0cf7779d03ef28d9021bf70bb3fb61cd49cc23193883d534d94' FROM usuario_app WHERE codigo_fotocheck='TDV-000138'
UNION ALL
SELECT id_usuario,'a1926cd894dbb9e759ed40074e71481c','aa473a9d7324caaa4decf5c024f7008b5a31b2a897334551106f5bd548552d177461bdd3e6d1b2364e96890c15e6caeb8269c3e2e74cb9028566eef277299dc5' FROM usuario_app WHERE codigo_fotocheck='TDV-000139'
UNION ALL
SELECT id_usuario,'7be8b39645b954ad82056f177fa2c296','cafecbc7d5a59d916c92f6470a186ed843a239d116de23ee264bbfca5ed0e30d4c2793f670fad1d6ed5f9d26779d2ce613de372e6495041bfd2512a3b971a751' FROM usuario_app WHERE codigo_fotocheck='TDV-000140'
UNION ALL
SELECT id_usuario,'5d6e2374f3fec2fa5643ffc906c5d839','4f64e53b3d21d452ed3fc8f288654952e8ac7790633fd0f43973caa9f33899ccd3b36f51870e189cd4821831ac8ec5d9639821a4dd3aae2fa0086859f0e31ee0' FROM usuario_app WHERE codigo_fotocheck='TDV-000211'
UNION ALL
SELECT id_usuario,'4a2a9054f9bc0b1d4aaaf71e1f5314e7','cb30179dce7ab10caca1edd6ffa467446cb5b0a41e038acc7a1574cb9354b24ee94ab7c63cd1b9fb3d0ccf454d508acfb7c37493e2358dfd78418ff65533dffb' FROM usuario_app WHERE codigo_fotocheck='TDV-000212'
UNION ALL
SELECT id_usuario,'c3c7dacff36f892ac10d1a0d38b73db7','246793aaeb63171227b09dc6e83322a85506c31528e1ca74b3e246e0708ec2843d6341192d9eb6e7731412ddded89a8ddff05e7fb2a653b913752b6183de45dc' FROM usuario_app WHERE codigo_fotocheck='TDV-000301'
UNION ALL
SELECT id_usuario,'b6ef3fd95ec4c279a4b7c5b8ffc3c451','76f6c85c3706a295dc9959133f66c3e51e874f7e4dfb199382bb2ae13dec57048c8a0e071640d436565f346a018a96ead7637ac5e5e8ab16dca2813a65a213e2' FROM usuario_app WHERE codigo_fotocheck='TDV-000302'
UNION ALL
SELECT id_usuario,'6b61d301cb13537c6178d3110db3d91a','05bf3e11188f01cf38cea2a61b181111392785e4dd051bbc1ec145d652ed5ded78a55e6834937fe65dda2c53e7feadde3f434b92b4d8d3a0ae1d155894c7c419' FROM usuario_app WHERE codigo_fotocheck='TDV-000303'
UNION ALL
SELECT id_usuario,'3b70c20a322f7110651a7c16d36f8a36','8a6ed64fbbf178ea90a8607cfaa53a59ac7c51d11d73e473fb4cf794be488f8d690501d2161452533bdb5494cb67386265a404009367e346f06f4502b3c3d0a3' FROM usuario_app WHERE codigo_fotocheck='TDV-000001'
UNION ALL
SELECT id_usuario,'18af41f6c5e1c515715debf1a4c91d1c','a72f20e45208a837e87e00be789180a99bdffadfb0da8ca9e8eccc5f06f177416014645af00d2e14df9690de5da7c9ceaedf1227f1cdae73e1faa1ad94702528' FROM usuario_app WHERE codigo_fotocheck='TDV-000213'
UNION ALL
SELECT id_usuario,'0e340b25fa888caa1c4bb2124871642c','36f4ac88fd46eb7b31082fcff44633924e7d8cd652ccbe58829a1ce0f00acf6eef1dd377f64cab28bb70290abcfec064934193f77e2b7be6fbcac2336b32d52e' FROM usuario_app WHERE codigo_fotocheck='TDV-000214'
UNION ALL
SELECT id_usuario,'969cd7133d140359d7d7c9e89d92a189','2c4637148fa75ab12d1b744b0584cbecedcec00792b58ba1665482153a8629c061b7327c170c300a4c26e1e200dae02a0d7c283e25ae7384850953d1f2243242' FROM usuario_app WHERE codigo_fotocheck='TDV-000215'
UNION ALL
SELECT id_usuario,'f480f14bb550d474a5cdb2cda45ac375','c814f8a2e3d32b6c36dcd4153579f80a2e31b24adf340f5c19baff55a6d45b386a69d61bcdab64f233dd6a0987d998dceafd877fdc675c20148d369a3a193c0a' FROM usuario_app WHERE codigo_fotocheck='TDV-000216'
UNION ALL
SELECT id_usuario,'9241f80e7efcc4be4f4ec105d495c9b1','282dea9176048ff44081785cef405a73bfd0a8d8ec907a9619b39421077ec129dee182b0b31a3ac3b9582a8981af9e6795b8b774a33011b5a072214a88990518' FROM usuario_app WHERE codigo_fotocheck='TDV-000217'
UNION ALL
SELECT id_usuario,'58a8e6452677f3f45c3f39cdc6700cc5','3d57ea247d8b5807c40107d158578dfbeef38903899a64a1e22286d7092d911ae7c5653fa8b982374fe19f2c6491193d3c06e8d9b3ecfaa93e44ae2e3193bf14' FROM usuario_app WHERE codigo_fotocheck='TDV-000218'
UNION ALL
SELECT id_usuario,'7691791b32f65fd004fa19e4766c28ba','4ffbc7aa83ac33e8b7f8defd9a718095f8955b35b156c312df858c56ae1001b5ba43770a4e6b0bc934d3e736daf6a485fccb83cdad6853207ff4dcc44a36f787' FROM usuario_app WHERE codigo_fotocheck='TDV-000219'
UNION ALL
SELECT id_usuario,'474853fffbf1e9d7fba1ac8a51ca4ec3','e7c3c99b61fb88347a063f64296f3e0a6301065be643b047eaac8e62c6d27f98a954af39e888cac8d959fdfe1e1b35046f260b8997ee5685af1230da0897316a' FROM usuario_app WHERE codigo_fotocheck='TDV-000220'
UNION ALL
SELECT id_usuario,'dfd3fb24510c9e6569a3c57c01caef4a','96eacf86df4e13e0ad5200ce586c578822e256b530bb2e11160a221bf3359b4fbe8a3757e745ef06f1e4163026b6bb3d8826633841464a491cdbfc7ee0ec45e9' FROM usuario_app WHERE codigo_fotocheck='TDV-000221'
UNION ALL
SELECT id_usuario,'15faeb2e761bed4751bbe60d1f17f02a','4e9b253acd44d349f650b431c321f3a0948ae70d0de1999d44b1789f9cb949cc9d3b02c8884b32d7fac873766b2d8b6380d461405968635c63a4d071f37c010a' FROM usuario_app WHERE codigo_fotocheck='TDV-000222'
UNION ALL
SELECT id_usuario,'f02ccaa365b965211bfb7768c7552d5b','0af5f971687d5559f00926095004ad9fa2aacfc128ba5654882645fd142a69c1a07688838ef001176315eb17aa73abbedd5ef47badee70b847415094bf779fc1' FROM usuario_app WHERE codigo_fotocheck='TDV-000141';

-- Catálogo de minietapas propuesto para el prototipo; validar con el equipo.
INSERT INTO subetapa(id_area,nombre,orden) VALUES
 (7,'Recepción de hilados',1),
 (7,'Inspección de lotes',2),
 (7,'Registro y liberación',3),
 (1,'Preparación de hilado',1),
 (1,'Montaje de máquina',2),
 (1,'Tejido',3),
 (1,'Control de gramaje',4),
 (2,'Preparación de tela',1),
 (2,'Preparación de receta',2),
 (2,'Teñido',3),
 (2,'Control de tono',4),
 (2,'Secado',5),
 (3,'Reposo de tela',1),
 (3,'Tizado y tendido',2),
 (3,'Corte',3),
 (3,'Numerado de piezas',4),
 (8,'Preparación de diseño',1),
 (8,'Estampado o bordado',2),
 (8,'Inspección',3),
 (4,'Preparación de piezas',1),
 (4,'Ensamblaje',2),
 (4,'Colocación de cuello',3),
 (4,'Costura de mangas',4),
 (4,'Control en línea',5),
 (5,'Limpieza de hilos',1),
 (5,'Planchado',2),
 (5,'Etiquetado',3),
 (5,'Revisión',4),
 (9,'Inspección visual',1),
 (9,'Medición de prendas',2),
 (9,'Muestreo',3),
 (9,'Validación de calidad',4),
 (6,'Clasificación',1),
 (6,'Doblado',2),
 (6,'Embolsado',3),
 (6,'Rotulado de cajas',4),
 (10,'Documentación',1),
 (10,'Consolidación',2),
 (10,'Carga y salida',3);

-- Habilitaciones de demostración: distintas labores por trabajador, con cobertura
-- para cada miniestapa y posibilidad de varias personas en la misma labor.
INSERT INTO usuario_subetapa(id_usuario,id_subetapa)
SELECT w.id_usuario,s.id_subetapa
FROM (SELECT id_usuario,id_area,ROW_NUMBER() OVER(PARTITION BY id_area ORDER BY id_usuario) AS rn,
 COUNT(*) OVER(PARTITION BY id_area) AS total FROM usuario_app WHERE perfil='OPERARIO' AND activo) w
JOIN subetapa s ON s.id_area=w.id_area
WHERE w.rn=1+MOD(s.orden-1,w.total) OR w.rn=1+MOD(s.orden,w.total);
-- Personal adicional con una labor principal, si todavía no tiene habilitación.
INSERT INTO usuario_subetapa(id_usuario,id_subetapa)
SELECT u.id_usuario,(SELECT MIN(s.id_subetapa) FROM subetapa s WHERE s.id_area=u.id_area)
FROM usuario_app u LEFT JOIN usuario_subetapa h ON h.id_usuario=u.id_usuario
WHERE u.perfil='OPERARIO' AND u.activo
AND EXISTS(SELECT 1 FROM subetapa s WHERE s.id_area=u.id_area)
AND h.id_usuario IS NULL;
-- María y Pedro están habilitados para trabajar juntos en ensamblaje.
INSERT INTO usuario_subetapa(id_usuario,id_subetapa)
SELECT u.id_usuario,s.id_subetapa FROM usuario_app u CROSS JOIN subetapa s
WHERE u.codigo_fotocheck IN ('TDV-000102','TDV-000104') AND s.id_area=4 AND s.orden=2
ON DUPLICATE KEY UPDATE habilitado=TRUE;

-- OPERACIÓN: llamadas exclusivamente desde backend autenticado.
-- p_actor debe proceder de la sesión validada, NUNCA del cuerpo de la petición.
DELIMITER $$
CREATE PROCEDURE sp_crear_pedido(IN p_actor INT UNSIGNED, IN p_codigo VARCHAR(20), IN p_cliente VARCHAR(100), IN p_prenda VARCHAR(100), IN p_cantidad INT UNSIGNED, IN p_entrega DATE, IN p_inicio DATE, IN p_prioridad VARCHAR(10), IN p_estampado BOOLEAN, IN p_fuente INT UNSIGNED)
BEGIN
 DECLARE v_id INT UNSIGNED; DECLARE v_area TINYINT UNSIGNED;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; SET @tdv_actor_id=NULL; RESIGNAL; END;
 SET @tdv_actor_id=NULL;
 START TRANSACTION;
 IF NOT EXISTS(SELECT 1 FROM usuario_app WHERE id_usuario=p_actor AND activo AND perfil IN ('PLANEAMIENTO','ADMINISTRADOR')) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Sin permiso para programar pedidos'; END IF;
 IF p_codigo IS NULL OR TRIM(p_codigo)='' OR p_cliente IS NULL OR TRIM(p_cliente)='' OR p_prenda IS NULL OR TRIM(p_prenda)='' OR p_cantidad IS NULL OR p_cantidad=0 OR p_inicio IS NULL OR p_entrega IS NULL OR p_inicio>p_entrega OR p_prioridad IS NULL OR p_prioridad NOT IN ('NORMAL','ALTA','URGENTE') OR p_estampado IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Datos del pedido incorrectos'; END IF;
 SET @tdv_actor_id=p_actor;
 SELECT a.id_area INTO v_area FROM area a JOIN subetapa s USING(id_area) WHERE a.es_productiva AND s.activa AND (p_estampado OR a.id_area<>8) ORDER BY a.orden_proceso,s.orden LIMIT 1;
 INSERT INTO pedido(codigo,cliente,prenda,cantidad,fecha_entrega,id_area_actual,avance_pct,estado,id_fuente,prioridad,fecha_inicio_programada,modo_seguimiento,creado_por)
 VALUES(UPPER(TRIM(p_codigo)),TRIM(p_cliente),TRIM(p_prenda),p_cantidad,p_entrega,v_area,0,'PROGRAMADO',p_fuente,p_prioridad,p_inicio,'SUBETAPA',p_actor);
 SET v_id=LAST_INSERT_ID();
 INSERT INTO pedido_subetapa(id_pedido,id_subetapa,secuencia)
 SELECT v_id,s.id_subetapa,ROW_NUMBER() OVER(ORDER BY a.orden_proceso,s.orden) FROM subetapa s JOIN area a USING(id_area) WHERE a.es_productiva AND s.activa AND (p_estampado OR a.id_area<>8) ORDER BY a.orden_proceso,s.orden;
 INSERT INTO pedido_avance(id_pedido,id_area,avance_pct,observacion,id_usuario) VALUES(v_id,v_area,0,'Pedido programado con ruta detallada',p_actor);
 COMMIT; SET @tdv_actor_id=NULL;
 SELECT v_id AS id_pedido;
END$$

CREATE PROCEDURE sp_asignar_operario(IN p_actor INT UNSIGNED, IN p_tarea BIGINT UNSIGNED, IN p_operario INT UNSIGNED)
BEGIN
 DECLARE v_ped INT UNSIGNED DEFAULT NULL; DECLARE v_area TINYINT UNSIGNED; DECLARE v_sub SMALLINT UNSIGNED; DECLARE v_estado VARCHAR(20); DECLARE v_ped_estado VARCHAR(20); DECLARE v_lock INT UNSIGNED;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; SET @tdv_actor_id=NULL; RESIGNAL; END;
 SET @tdv_actor_id=NULL; START TRANSACTION;
 SELECT id_pedido INTO v_ped FROM pedido_subetapa WHERE id_pedido_subetapa=p_tarea;
 IF v_ped IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Tarea inexistente'; END IF;
 SELECT id_pedido,estado INTO v_lock,v_ped_estado FROM pedido WHERE id_pedido=v_ped FOR UPDATE;
 SELECT s.id_area,t.id_subetapa,t.estado INTO v_area,v_sub,v_estado FROM pedido_subetapa t JOIN subetapa s USING(id_subetapa) WHERE t.id_pedido_subetapa=p_tarea FOR UPDATE;
 IF v_ped_estado NOT IN ('PROGRAMADO','EN_PROCESO') OR v_estado NOT IN ('PENDIENTE','EN_PROCESO') THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La tarea no admite nuevas asignaciones'; END IF;
 IF NOT EXISTS(SELECT 1 FROM usuario_app WHERE id_usuario=p_actor AND activo AND perfil='SUPERVISOR' AND id_area=v_area) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Solo supervisor del área'; END IF;
 IF NOT EXISTS(SELECT 1 FROM usuario_app u JOIN usuario_subetapa h USING(id_usuario) WHERE u.id_usuario=p_operario AND u.activo AND u.perfil='OPERARIO' AND u.id_area=v_area AND h.id_subetapa=v_sub AND h.habilitado) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Operario no habilitado para esta actividad'; END IF;
 SET @tdv_actor_id=p_actor;
 IF EXISTS(SELECT 1 FROM asignacion_pedido WHERE id_pedido_subetapa=p_tarea AND id_operario=p_operario AND estado<>'CANCELADA') THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Operario ya asignado'; END IF;
 INSERT INTO asignacion_pedido(id_pedido_subetapa,id_operario,asignado_por) VALUES(p_tarea,p_operario,p_actor)
 ON DUPLICATE KEY UPDATE estado='ASIGNADA',asignado_por=p_actor,asignada_en=NOW(),enviada_en=NULL,observacion=NULL;
 INSERT INTO notificacion(id_usuario,id_pedido,mensaje) VALUES(p_operario,v_ped,'Tienes una nueva actividad asignada');
 COMMIT; SET @tdv_actor_id=NULL;
END$$

-- Cancelar una asignación pendiente por ausencia/reasignación; conserva auditoría.
CREATE PROCEDURE sp_cancelar_asignacion(IN p_actor INT UNSIGNED, IN p_asignacion BIGINT UNSIGNED, IN p_motivo VARCHAR(500))
BEGIN
 DECLARE v_ped INT UNSIGNED DEFAULT NULL; DECLARE v_tarea BIGINT UNSIGNED; DECLARE v_area TINYINT UNSIGNED; DECLARE v_estado VARCHAR(20); DECLARE v_pestado VARCHAR(20);
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; SET @tdv_actor_id=NULL; RESIGNAL; END;
 SET @tdv_actor_id=NULL; START TRANSACTION;
 SELECT t.id_pedido,t.id_pedido_subetapa,s.id_area INTO v_ped,v_tarea,v_area FROM asignacion_pedido ap JOIN pedido_subetapa t USING(id_pedido_subetapa) JOIN subetapa s USING(id_subetapa) WHERE ap.id_asignacion=p_asignacion;
 IF v_ped IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Asignación inexistente'; END IF;
 SELECT estado INTO v_pestado FROM pedido WHERE id_pedido=v_ped FOR UPDATE;
 SELECT estado INTO v_estado FROM pedido_subetapa WHERE id_pedido_subetapa=v_tarea FOR UPDATE;
 IF v_pestado NOT IN ('PROGRAMADO','EN_PROCESO','DETENIDO') OR v_estado NOT IN ('PENDIENTE','EN_PROCESO') OR p_motivo IS NULL OR CHAR_LENGTH(TRIM(p_motivo))<5 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se puede cancelar esta asignación'; END IF;
 IF NOT EXISTS(SELECT 1 FROM usuario_app WHERE id_usuario=p_actor AND activo AND perfil='SUPERVISOR' AND id_area=v_area) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Solo supervisor del área'; END IF;
 IF NOT EXISTS(SELECT 1 FROM asignacion_pedido WHERE id_asignacion=p_asignacion AND estado IN ('ASIGNADA','RECHAZADA')) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Solo asignaciones pendientes'; END IF;
 SET @tdv_actor_id=p_actor;
 UPDATE asignacion_pedido SET estado='CANCELADA',observacion=TRIM(p_motivo) WHERE id_asignacion=p_asignacion;
 IF v_estado='EN_PROCESO' AND EXISTS(SELECT 1 FROM asignacion_pedido WHERE id_pedido_subetapa=v_tarea AND estado='ENVIADA') AND NOT EXISTS(SELECT 1 FROM asignacion_pedido WHERE id_pedido_subetapa=v_tarea AND estado NOT IN ('ENVIADA','CANCELADA')) THEN
  UPDATE pedido_subetapa SET estado='POR_VALIDAR' WHERE id_pedido_subetapa=v_tarea;
 END IF;
 INSERT INTO notificacion(id_usuario,id_pedido,mensaje) SELECT id_operario,v_ped,'Tu asignación fue cancelada' FROM asignacion_pedido WHERE id_asignacion=p_asignacion;
 COMMIT; SET @tdv_actor_id=NULL;
END$$

-- Un operario solo envía su propia asignación; todos los asignados deben enviar.
CREATE PROCEDURE sp_enviar_avance(IN p_actor INT UNSIGNED, IN p_tarea BIGINT UNSIGNED, IN p_observacion VARCHAR(500))
BEGIN
 DECLARE v_ped INT UNSIGNED DEFAULT NULL; DECLARE v_area TINYINT UNSIGNED; DECLARE v_estado VARCHAR(20); DECLARE v_ped_estado VARCHAR(20); DECLARE v_actual TINYINT UNSIGNED; DECLARE v_seq SMALLINT UNSIGNED;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; SET @tdv_actor_id=NULL; RESIGNAL; END;
 SET @tdv_actor_id=NULL; START TRANSACTION;
 SELECT id_pedido INTO v_ped FROM pedido_subetapa WHERE id_pedido_subetapa=p_tarea;
 IF v_ped IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Tarea inexistente'; END IF;
 SELECT estado,id_area_actual INTO v_ped_estado,v_actual FROM pedido WHERE id_pedido=v_ped FOR UPDATE;
 SELECT s.id_area,t.estado,t.secuencia INTO v_area,v_estado,v_seq FROM pedido_subetapa t JOIN subetapa s USING(id_subetapa) WHERE t.id_pedido_subetapa=p_tarea FOR UPDATE;
 IF v_ped_estado NOT IN ('PROGRAMADO','EN_PROCESO') OR v_area<>v_actual OR v_estado NOT IN ('PENDIENTE','EN_PROCESO') OR EXISTS(SELECT 1 FROM pedido_subetapa WHERE id_pedido=v_ped AND secuencia<v_seq AND estado<>'VALIDADA') THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Actividad fuera de secuencia o pedido detenido'; END IF;
 IF NOT EXISTS(SELECT 1 FROM usuario_app u JOIN asignacion_pedido ap ON ap.id_operario=u.id_usuario JOIN pedido_subetapa t ON t.id_pedido_subetapa=ap.id_pedido_subetapa JOIN usuario_subetapa h ON h.id_usuario=u.id_usuario AND h.id_subetapa=t.id_subetapa WHERE u.id_usuario=p_actor AND u.activo AND u.perfil='OPERARIO' AND u.id_area=v_area AND h.habilitado AND ap.id_pedido_subetapa=p_tarea AND ap.estado IN ('ASIGNADA','RECHAZADA')) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No tienes una asignación disponible'; END IF;
 IF p_observacion IS NULL OR CHAR_LENGTH(TRIM(p_observacion))<3 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Describe el trabajo realizado'; END IF;
 SET @tdv_actor_id=p_actor;
 UPDATE asignacion_pedido SET estado='ENVIADA',enviada_en=NOW(),observacion=TRIM(p_observacion) WHERE id_pedido_subetapa=p_tarea AND id_operario=p_actor;
 UPDATE pedido_subetapa SET estado='EN_PROCESO',iniciada_en=COALESCE(iniciada_en,NOW()) WHERE id_pedido_subetapa=p_tarea;
 UPDATE pedido SET estado='EN_PROCESO' WHERE id_pedido=v_ped;
 IF NOT EXISTS(SELECT 1 FROM asignacion_pedido WHERE id_pedido_subetapa=p_tarea AND estado NOT IN ('ENVIADA','CANCELADA')) THEN
  UPDATE pedido_subetapa SET estado='POR_VALIDAR' WHERE id_pedido_subetapa=p_tarea;
  INSERT INTO notificacion(id_usuario,id_pedido,mensaje) SELECT id_usuario,v_ped,'Actividad lista para validación' FROM usuario_app WHERE activo AND perfil='SUPERVISOR' AND id_area=v_area;
 END IF;
 COMMIT; SET @tdv_actor_id=NULL;
END$$

-- Aprobar última actividad del área equivale a autorizar su traslado explícitamente.
-- No se autoriza automáticamente por un chatbot. El supervisor elige la decisión.
CREATE PROCEDURE sp_validar_subetapa(IN p_actor INT UNSIGNED, IN p_tarea BIGINT UNSIGNED, IN p_decision VARCHAR(12), IN p_observacion VARCHAR(500))
BEGIN
 DECLARE v_ped INT UNSIGNED DEFAULT NULL; DECLARE v_area TINYINT UNSIGNED; DECLARE v_actual TINYINT UNSIGNED; DECLARE v_next TINYINT UNSIGNED DEFAULT NULL; DECLARE v_ped_estado VARCHAR(20); DECLARE v_estado VARCHAR(20); DECLARE v_seq SMALLINT UNSIGNED; DECLARE v_total INT; DECLARE v_done INT; DECLARE v_pct DECIMAL(5,2); DECLARE v_nota VARCHAR(255);
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; SET @tdv_actor_id=NULL; RESIGNAL; END;
 SET @tdv_actor_id=NULL; START TRANSACTION;
 SELECT id_pedido INTO v_ped FROM pedido_subetapa WHERE id_pedido_subetapa=p_tarea;
 IF v_ped IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Tarea inexistente'; END IF;
 SELECT estado,id_area_actual INTO v_ped_estado,v_actual FROM pedido WHERE id_pedido=v_ped FOR UPDATE;
 SELECT s.id_area,t.estado,t.secuencia INTO v_area,v_estado,v_seq FROM pedido_subetapa t JOIN subetapa s USING(id_subetapa) WHERE t.id_pedido_subetapa=p_tarea FOR UPDATE;
 IF v_ped_estado<>'EN_PROCESO' OR v_area<>v_actual OR v_estado<>'POR_VALIDAR' OR EXISTS(SELECT 1 FROM pedido_subetapa WHERE id_pedido=v_ped AND secuencia<v_seq AND estado<>'VALIDADA') THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La actividad no está disponible para validar'; END IF;
 IF NOT EXISTS(SELECT 1 FROM usuario_app WHERE id_usuario=p_actor AND activo AND perfil='SUPERVISOR' AND id_area=v_area) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Solo supervisor del área'; END IF;
 IF p_decision IS NULL OR p_decision NOT IN ('APROBADA','RECHAZADA') OR p_observacion IS NULL OR CHAR_LENGTH(TRIM(p_observacion))<3 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Indica decisión y observación'; END IF;
 IF p_decision='APROBADA' AND EXISTS(SELECT 1 FROM incidencia i JOIN tipo_incidencia ti USING(id_tipo) WHERE i.id_pedido=v_ped AND i.estado<>'CERRADA' AND ti.criticidad IN ('ALTA','CRITICA')) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Incidencia crítica pendiente de atención humana'; END IF;
 IF NOT EXISTS(SELECT 1 FROM asignacion_pedido WHERE id_pedido_subetapa=p_tarea AND estado='ENVIADA') OR EXISTS(SELECT 1 FROM asignacion_pedido WHERE id_pedido_subetapa=p_tarea AND estado NOT IN ('ENVIADA','CANCELADA')) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Faltan envíos de trabajadores'; END IF;
 SET @tdv_actor_id=p_actor;
 INSERT INTO validacion_subetapa(id_pedido_subetapa,id_supervisor,decision,observacion) VALUES(p_tarea,p_actor,p_decision,TRIM(p_observacion));
 IF p_decision='RECHAZADA' THEN
  UPDATE pedido_subetapa SET estado='EN_PROCESO' WHERE id_pedido_subetapa=p_tarea;
  UPDATE asignacion_pedido SET estado='RECHAZADA' WHERE id_pedido_subetapa=p_tarea AND estado='ENVIADA';
 ELSE
  UPDATE pedido_subetapa SET estado='VALIDADA',validada_por=p_actor,validada_en=NOW() WHERE id_pedido_subetapa=p_tarea;
  UPDATE asignacion_pedido SET estado='VALIDADA' WHERE id_pedido_subetapa=p_tarea AND estado='ENVIADA';
  SELECT COUNT(*),SUM(estado='VALIDADA') INTO v_total,v_done FROM pedido_subetapa WHERE id_pedido=v_ped;
  SET v_pct=ROUND(100*v_done/v_total,2);
  IF v_done=v_total THEN
   UPDATE pedido SET avance_pct=100,estado='DESPACHADO' WHERE id_pedido=v_ped;
   SET v_nota='Ruta completada, salida validada';
  ELSE
   SELECT s.id_area INTO v_next FROM pedido_subetapa t JOIN subetapa s USING(id_subetapa) WHERE t.id_pedido=v_ped AND t.estado<>'VALIDADA' ORDER BY t.secuencia LIMIT 1;
   UPDATE pedido SET avance_pct=v_pct,id_area_actual=v_next,estado='EN_PROCESO' WHERE id_pedido=v_ped;
   SET v_nota=IF(v_next=v_area,'Minietapa aprobada','Área completada y traslado autorizado');
   IF v_next<>v_area THEN
    INSERT INTO notificacion(id_usuario,id_pedido,mensaje) SELECT id_usuario,v_ped,'Pedido recibido en tu área' FROM usuario_app WHERE activo AND perfil='SUPERVISOR' AND id_area=v_next;
   END IF;
  END IF;
  INSERT INTO pedido_avance(id_pedido,id_area,avance_pct,observacion,id_usuario) VALUES(v_ped,v_area,v_pct,v_nota,p_actor);
 END IF;
 INSERT INTO notificacion(id_usuario,id_pedido,mensaje) SELECT id_operario,v_ped,CONCAT('Actividad ',LOWER(p_decision)) FROM asignacion_pedido WHERE id_pedido_subetapa=p_tarea AND estado<>'CANCELADA';
 COMMIT; SET @tdv_actor_id=NULL;
END$$
DELIMITER ;

-- Vistas para el dashboard y la API. El backend debe filtrar por usuario/área.
CREATE VIEW v_pedido_estado AS
SELECT p.id_pedido,p.codigo,p.cliente,p.prenda,p.cantidad,p.fecha_entrega,p.fecha_inicio_programada,p.prioridad,p.modo_seguimiento,p.id_area_actual,a.nombre AS area_actual,p.avance_pct,p.estado,f.titulo AS fuente,f.version AS version_fuente,p.actualizado_en,DATEDIFF(p.fecha_entrega,CURDATE()) AS dias_para_entrega
FROM pedido p JOIN area a ON a.id_area=p.id_area_actual JOIN fuente_documento f ON f.id_fuente=p.id_fuente;
CREATE VIEW v_ruta_pedido AS
SELECT t.id_pedido_subetapa,t.id_pedido,p.codigo,t.secuencia,s.id_subetapa,s.id_area,a.nombre AS area,s.nombre AS subetapa,t.estado,t.iniciada_en,t.validada_en,t.validada_por
FROM pedido_subetapa t JOIN pedido p USING(id_pedido) JOIN subetapa s USING(id_subetapa) JOIN area a USING(id_area);
CREATE VIEW v_mis_labores AS
SELECT ap.id_asignacion,ap.id_operario,ap.asignado_por,u.nombre AS operario,t.id_pedido_subetapa,t.id_pedido,t.codigo,t.area,t.id_area,t.subetapa,t.secuencia,t.estado AS estado_subetapa,ap.estado AS estado_asignacion,ap.observacion,ap.asignada_en,ap.enviada_en
FROM asignacion_pedido ap JOIN v_ruta_pedido t USING(id_pedido_subetapa) JOIN usuario_app u ON u.id_usuario=ap.id_operario;
CREATE VIEW v_avance_area AS
SELECT id_pedido,codigo,id_area,area,COUNT(*) AS mini_total,SUM(estado='VALIDADA') AS mini_validadas,ROUND(100*SUM(estado='VALIDADA')/COUNT(*),2) AS avance_area_pct
FROM v_ruta_pedido GROUP BY id_pedido,codigo,id_area,area;
CREATE VIEW v_equipo AS SELECT u.id_usuario,u.codigo_fotocheck,u.nombre,u.perfil,u.activo,u.id_area,a.nombre AS area FROM usuario_app u LEFT JOIN area a USING(id_area);
CREATE VIEW v_incidencias AS SELECT i.id_incidencia,i.id_usuario,i.id_pedido,p.codigo,t.nombre AS tipo,t.criticidad,i.descripcion,i.estado,i.registrada_en,i.atendido_por,i.resolucion,r.id_rol,r.nombre AS responsable,r.contacto,r.id_area AS area_responsable FROM incidencia i JOIN tipo_incidencia t USING(id_tipo) JOIN rol_responsable r USING(id_rol) LEFT JOIN pedido p USING(id_pedido);
CREATE VIEW v_procedimientos AS SELECT p.id_procedimiento,p.codigo,p.titulo,p.id_area,a.nombre AS area,p.contenido,p.palabras_clave,p.version,p.fecha_vigencia,f.titulo AS fuente,f.version AS version_fuente,f.fecha_publicacion,f.ubicacion FROM procedimiento p JOIN fuente_documento f USING(id_fuente) JOIN area a USING(id_area) WHERE p.estado='VIGENTE';
CREATE VIEW v_consultas_sin_respuesta AS SELECT c.id_consulta,c.realizada_en,c.tipo,c.texto,c.id_usuario,u.perfil,u.id_area,r.nombre AS derivado_a FROM consulta c JOIN usuario_app u USING(id_usuario) LEFT JOIN rol_responsable r ON r.id_rol=c.id_rol_derivado WHERE NOT c.respondida;

-- Asistente: recuperación de candidatos, no generación de instrucciones nuevas.
-- Backend evalúa pertinencia, registra consulta y deriva cuando no hay sustento.
DELIMITER $$
CREATE PROCEDURE sp_buscar_procedimiento(IN p_actor INT UNSIGNED, IN p_pregunta VARCHAR(500))
BEGIN
 IF NOT EXISTS(SELECT 1 FROM usuario_app WHERE id_usuario=p_actor AND activo) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Usuario no autorizado'; END IF;
 SELECT p.id_procedimiento,p.codigo,p.titulo,a.nombre AS area,p.contenido,p.version,p.fecha_vigencia,f.titulo AS fuente,f.version AS version_fuente,f.fecha_publicacion,
 MATCH(p.titulo,p.contenido,p.palabras_clave) AGAINST(p_pregunta IN NATURAL LANGUAGE MODE) AS relevancia
 FROM procedimiento p JOIN area a USING(id_area) JOIN fuente_documento f USING(id_fuente)
 WHERE p.estado='VIGENTE' AND MATCH(p.titulo,p.contenido,p.palabras_clave) AGAINST(p_pregunta IN NATURAL LANGUAGE MODE)>0 ORDER BY relevancia DESC LIMIT 3;
END$$
CREATE PROCEDURE sp_consultar_pedido(IN p_actor INT UNSIGNED, IN p_codigo VARCHAR(20))
BEGIN
 DECLARE v_perfil VARCHAR(20) DEFAULT NULL;
 SELECT perfil INTO v_perfil FROM usuario_app WHERE id_usuario=p_actor AND activo;
 IF v_perfil IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Usuario no autorizado'; END IF;
 SELECT id_pedido,codigo,IF(v_perfil='OPERARIO','Reservado',cliente) AS cliente,prenda,cantidad,fecha_entrega,area_actual,avance_pct,estado,fuente,version_fuente,actualizado_en,modo_seguimiento FROM v_pedido_estado WHERE codigo=UPPER(TRIM(p_codigo));
END$$
CREATE PROCEDURE sp_registrar_incidencia(IN p_actor INT UNSIGNED, IN p_tipo SMALLINT UNSIGNED, IN p_codigo VARCHAR(20), IN p_desc VARCHAR(500))
BEGIN
 DECLARE v_ped INT UNSIGNED DEFAULT NULL; DECLARE v_inc INT UNSIGNED; DECLARE v_rol SMALLINT UNSIGNED DEFAULT NULL;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; SET @tdv_actor_id=NULL; RESIGNAL; END;
 SET @tdv_actor_id=NULL; START TRANSACTION;
 IF NOT EXISTS(SELECT 1 FROM usuario_app WHERE id_usuario=p_actor AND activo) OR p_desc IS NULL OR CHAR_LENGTH(TRIM(p_desc))<10 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Usuario o descripción no válidos'; END IF;
 SELECT id_rol INTO v_rol FROM tipo_incidencia WHERE id_tipo=p_tipo;
 IF v_rol IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Tipo de incidencia inexistente'; END IF;
 IF p_codigo IS NOT NULL AND TRIM(p_codigo)<>'' THEN
  SELECT id_pedido INTO v_ped FROM pedido WHERE codigo=UPPER(TRIM(p_codigo));
  IF v_ped IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Pedido inexistente'; END IF;
 END IF;
 SET @tdv_actor_id=p_actor;
 INSERT INTO incidencia(id_usuario,id_tipo,id_pedido,descripcion,estado) VALUES(p_actor,p_tipo,v_ped,TRIM(p_desc),'DERIVADA');
 SET v_inc=LAST_INSERT_ID();
 INSERT INTO consulta(id_usuario,tipo,texto,respondida,id_pedido,id_rol_derivado) VALUES(p_actor,'INCIDENCIA',TRIM(p_desc),TRUE,v_ped,v_rol);
 COMMIT; SET @tdv_actor_id=NULL;
 SELECT id_incidencia,tipo,criticidad,responsable,contacto,estado FROM v_incidencias WHERE id_incidencia=v_inc;
END$$
CREATE PROCEDURE sp_verificar_auditoria()
BEGIN
 DECLARE v_errores BIGINT; DECLARE v_head CHAR(64); DECLARE v_last CHAR(64);
 SELECT COUNT(*) INTO v_errores FROM (SELECT hash_anterior,hash_actual,LAG(hash_actual) OVER(ORDER BY id_auditoria) AS esperado,
 SHA2(CAST(JSON_ARRAY(hash_anterior,tabla,operacion,id_registro,CAST(datos_antes AS CHAR),CAST(datos_despues AS CHAR),usuario_bd,CAST(id_usuario_app AS CHAR),DATE_FORMAT(fecha,'%Y-%m-%d %H:%i:%s.%f')) AS CHAR),256) AS calculado FROM auditoria) AS x WHERE NOT(hash_anterior<=>esperado) OR NOT(hash_actual<=>calculado);
 SELECT ultimo_hash INTO v_head FROM auditoria_cabeza WHERE id=1;
 SET v_last=(SELECT hash_actual FROM auditoria ORDER BY id_auditoria DESC LIMIT 1);
 SELECT v_errores AS registros_inconsistentes,IF(v_errores=0 AND (v_head<=>v_last),'INTEGRA','REVISAR') AS estado_cadena;
END$$
DELIMITER ;

DELIMITER $$
CREATE PROCEDURE sp_registrar_consulta(IN p_actor INT UNSIGNED, IN p_tipo VARCHAR(20), IN p_texto VARCHAR(500), IN p_respondida BOOLEAN, IN p_procedimiento INT UNSIGNED, IN p_pedido INT UNSIGNED, IN p_responsable SMALLINT UNSIGNED)
BEGIN
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN SET @tdv_actor_id=NULL; RESIGNAL; END;
 SET @tdv_actor_id=NULL;
 IF NOT EXISTS(SELECT 1 FROM usuario_app WHERE id_usuario=p_actor AND activo) OR p_tipo IS NULL OR p_tipo NOT IN ('PROCEDIMIENTO','PEDIDO','INCIDENCIA') OR p_texto IS NULL OR TRIM(p_texto)='' OR p_respondida IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Consulta no válida'; END IF;
 IF p_tipo='PROCEDIMIENTO' AND p_respondida AND NOT EXISTS(SELECT 1 FROM procedimiento WHERE id_procedimiento=p_procedimiento AND estado='VIGENTE') THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Se requiere fuente vigente'; END IF;
 IF p_tipo='PEDIDO' AND p_respondida AND p_pedido IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Se requiere pedido'; END IF;
 IF NOT p_respondida AND p_responsable IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Se requiere derivación humana'; END IF;
 SET @tdv_actor_id=p_actor;
 INSERT INTO consulta(id_usuario,tipo,texto,respondida,id_procedimiento,id_pedido,id_rol_derivado) VALUES(p_actor,p_tipo,TRIM(p_texto),p_respondida,p_procedimiento,p_pedido,p_responsable);
 SET @tdv_actor_id=NULL;
END$$
CREATE PROCEDURE sp_atender_incidencia(IN p_actor INT UNSIGNED, IN p_id INT UNSIGNED, IN p_estado VARCHAR(20), IN p_nota VARCHAR(500))
BEGIN
 DECLARE v_area TINYINT UNSIGNED; DECLARE v_actual VARCHAR(20) DEFAULT NULL;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; SET @tdv_actor_id=NULL; RESIGNAL; END;
 SET @tdv_actor_id=NULL; START TRANSACTION;
 SELECT i.estado,r.id_area INTO v_actual,v_area FROM incidencia i JOIN tipo_incidencia t USING(id_tipo) JOIN rol_responsable r USING(id_rol) WHERE i.id_incidencia=p_id FOR UPDATE;
 IF v_actual IS NULL OR v_actual='CERRADA' OR p_estado IS NULL OR p_estado NOT IN ('EN_ATENCION','CERRADA') OR p_nota IS NULL OR CHAR_LENGTH(TRIM(p_nota))<5 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Incidencia o decisión incorrecta'; END IF;
 IF NOT EXISTS(SELECT 1 FROM usuario_app WHERE id_usuario=p_actor AND activo AND (perfil='ADMINISTRADOR' OR (perfil='SUPERVISOR' AND id_area=v_area) OR (perfil='PLANEAMIENTO' AND (v_area IS NULL OR v_area=12)))) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No eres responsable autorizado'; END IF;
 SET @tdv_actor_id=p_actor;
 UPDATE incidencia SET estado=p_estado,atendido_por=p_actor,resolucion=TRIM(p_nota),cerrada_en=IF(p_estado='CERRADA',NOW(),NULL) WHERE id_incidencia=p_id;
 INSERT INTO notificacion(id_usuario,id_pedido,mensaje) SELECT id_usuario,id_pedido,CONCAT('Incidencia ',p_estado) FROM incidencia WHERE id_incidencia=p_id;
 COMMIT; SET @tdv_actor_id=NULL;
END$$
CREATE PROCEDURE sp_control_pedido(IN p_actor INT UNSIGNED, IN p_pedido INT UNSIGNED, IN p_detener BOOLEAN, IN p_nota VARCHAR(255))
BEGIN
 DECLARE v_estado VARCHAR(20) DEFAULT NULL; DECLARE v_area TINYINT UNSIGNED; DECLARE v_pct DECIMAL(5,2);
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; SET @tdv_actor_id=NULL; RESIGNAL; END;
 SET @tdv_actor_id=NULL; START TRANSACTION;
 SELECT estado,id_area_actual,avance_pct INTO v_estado,v_area,v_pct FROM pedido WHERE id_pedido=p_pedido AND modo_seguimiento='SUBETAPA' FOR UPDATE;
 IF v_estado IS NULL OR p_detener IS NULL OR (p_detener AND v_estado NOT IN ('PROGRAMADO','EN_PROCESO')) OR (NOT p_detener AND v_estado<>'DETENIDO') OR p_nota IS NULL OR CHAR_LENGTH(TRIM(p_nota))<5 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No se puede realizar esta acción'; END IF;
 IF NOT EXISTS(SELECT 1 FROM usuario_app WHERE id_usuario=p_actor AND activo AND (perfil='ADMINISTRADOR' OR (perfil='SUPERVISOR' AND id_area=v_area))) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Sin autorización para detener o reanudar'; END IF;
 IF NOT p_detener AND EXISTS(SELECT 1 FROM incidencia i JOIN tipo_incidencia t USING(id_tipo) WHERE i.id_pedido=p_pedido AND i.estado<>'CERRADA' AND t.criticidad IN ('ALTA','CRITICA')) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Hay incidencias críticas pendientes'; END IF;
 SET @tdv_actor_id=p_actor;
 UPDATE pedido SET estado=IF(p_detener,'DETENIDO','EN_PROCESO') WHERE id_pedido=p_pedido;
 INSERT INTO pedido_avance(id_pedido,id_area,avance_pct,observacion,id_usuario) VALUES(p_pedido,v_area,v_pct,TRIM(p_nota),p_actor);
 COMMIT; SET @tdv_actor_id=NULL;
END$$
DELIMITER ;

-- DATOS DE DEMOSTRACIÓN NUEVOS: 6 pedidos detallados (los 50 originales se conservan en modo AREA).
SET @plan=(SELECT id_usuario FROM usuario_app WHERE codigo_fotocheck='TDV-000301');
CALL sp_crear_pedido(@plan,'PED-DEMO-0001','Cliente demo A','Polo piqué',1200,'2026-12-22','2026-12-14','ALTA',FALSE,5);
CALL sp_crear_pedido(@plan,'PED-DEMO-0002','Cliente demo B','Camiseta estampada',850,'2026-12-24','2026-12-14','NORMAL',TRUE,5);
CALL sp_crear_pedido(@plan,'PED-DEMO-0003','Cliente demo C','Sudadera',650,'2026-12-28','2026-12-14','NORMAL',FALSE,5);
CALL sp_crear_pedido(@plan,'PED-DEMO-0004','Cliente demo D','Camiseta bordada',1400,'2026-12-30','2026-12-14','URGENTE',TRUE,5);
CALL sp_crear_pedido(@plan,'PED-DEMO-0005','Cliente demo E','Polo manga larga',2000,'2027-01-04','2026-12-14','NORMAL',FALSE,5);
CALL sp_crear_pedido(@plan,'PED-DEMO-0006','Cliente demo F','Polo deportivo',900,'2027-01-08','2026-12-14','NORMAL',FALSE,5);
-- Escenarios sintéticos: 1 en Costura, 2 en Tintorería, 3 programado,
-- 4 detenido en Corte, 5 en Empaque, 6 con todas las actividades validadas.
-- Se generan asignaciones de prueba también para actividades futuras.
SET @tdv_actor_id=@plan;
CREATE TEMPORARY TABLE demo_objetivo(codigo VARCHAR(20) PRIMARY KEY,area_obj TINYINT UNSIGNED,mini_obj TINYINT UNSIGNED,estado_obj VARCHAR(20));
INSERT INTO demo_objetivo VALUES ('PED-DEMO-0001',4,2,'EN_PROCESO'),('PED-DEMO-0002',2,3,'EN_PROCESO'),('PED-DEMO-0003',7,1,'PROGRAMADO'),('PED-DEMO-0004',3,2,'DETENIDO'),('PED-DEMO-0005',6,2,'EN_PROCESO'),('PED-DEMO-0006',10,4,'DESPACHADO');
UPDATE pedido_subetapa t JOIN pedido p USING(id_pedido) JOIN demo_objetivo d USING(codigo) JOIN subetapa s USING(id_subetapa) JOIN area a ON a.id_area=s.id_area JOIN area ao ON ao.id_area=d.area_obj
SET t.estado=IF(a.orden_proceso<ao.orden_proceso OR (a.id_area=d.area_obj AND s.orden<d.mini_obj),'VALIDADA','PENDIENTE'),
 t.validada_por=IF(a.orden_proceso<ao.orden_proceso OR (a.id_area=d.area_obj AND s.orden<d.mini_obj),(SELECT MIN(u.id_usuario) FROM usuario_app u WHERE u.activo AND u.perfil='SUPERVISOR' AND u.id_area=s.id_area),NULL),
 t.validada_en=IF(a.orden_proceso<ao.orden_proceso OR (a.id_area=d.area_obj AND s.orden<d.mini_obj),'2026-12-14 08:00:00',NULL),
 t.iniciada_en=IF(a.orden_proceso<ao.orden_proceso OR (a.id_area=d.area_obj AND s.orden<d.mini_obj),'2026-12-14 07:00:00',NULL);
-- Una o más asignaciones por cada minietapa. Rotación entre trabajadores habilitados.
INSERT INTO asignacion_pedido(id_pedido_subetapa,id_operario,asignado_por,estado,asignada_en,enviada_en,observacion)
SELECT t.id_pedido_subetapa,
 w.id_usuario,
 (SELECT MIN(u.id_usuario) FROM usuario_app u WHERE u.activo AND u.perfil='SUPERVISOR' AND u.id_area=s.id_area),
 IF(t.estado='VALIDADA','VALIDADA','ASIGNADA'),'2026-12-14 06:45:00',IF(t.estado='VALIDADA','2026-12-14 07:45:00',NULL),IF(t.estado='VALIDADA','Actividad simulada completada',NULL)
FROM pedido_subetapa t JOIN pedido p USING(id_pedido) JOIN subetapa s USING(id_subetapa) JOIN demo_objetivo d USING(codigo)
JOIN (SELECT h.id_subetapa,u.id_usuario,ROW_NUMBER() OVER(PARTITION BY h.id_subetapa ORDER BY u.id_usuario) AS rn,COUNT(*) OVER(PARTITION BY h.id_subetapa) AS total FROM usuario_subetapa h JOIN usuario_app u USING(id_usuario) JOIN subetapa z USING(id_subetapa) WHERE u.activo AND u.perfil='OPERARIO' AND u.id_area=z.id_area AND h.habilitado) w ON w.id_subetapa=s.id_subetapa AND w.rn=1+MOD(t.secuencia+p.id_pedido,w.total);
-- Costura del pedido 1: María y Pedro comparten el ensamblaje.
INSERT INTO asignacion_pedido(id_pedido_subetapa,id_operario,asignado_por,estado,asignada_en)
SELECT t.id_pedido_subetapa,u.id_usuario,3,'ASIGNADA','2026-12-14 09:00:00' FROM pedido_subetapa t JOIN pedido p USING(id_pedido) JOIN subetapa s USING(id_subetapa) CROSS JOIN usuario_app u
LEFT JOIN asignacion_pedido x ON x.id_pedido_subetapa=t.id_pedido_subetapa AND x.id_operario=u.id_usuario
WHERE p.codigo='PED-DEMO-0001' AND s.id_area=4 AND s.orden=2 AND u.codigo_fotocheck IN ('TDV-000102','TDV-000104') AND x.id_asignacion IS NULL;
-- El trabajador que ya fue asignado por rotación también participa en la actividad.
UPDATE asignacion_pedido ap JOIN pedido_subetapa t USING(id_pedido_subetapa) JOIN pedido p USING(id_pedido) JOIN subetapa s USING(id_subetapa)
SET ap.estado='ENVIADA',ap.enviada_en='2026-12-14 10:00:00',ap.observacion='Trabajo de ensamblaje simulado, listo para revisión'
WHERE p.codigo='PED-DEMO-0001' AND s.id_area=4 AND s.orden=2;
UPDATE pedido_subetapa t JOIN pedido p USING(id_pedido) JOIN subetapa s USING(id_subetapa)
SET t.estado='POR_VALIDAR',t.iniciada_en='2026-12-14 09:00:00' WHERE p.codigo='PED-DEMO-0001' AND s.id_area=4 AND s.orden=2;
INSERT INTO validacion_subetapa(id_pedido_subetapa,id_supervisor,decision,observacion,fecha)
SELECT t.id_pedido_subetapa,t.validada_por,'APROBADA','Validación histórica simulada para la demo','2026-12-14 08:00:00' FROM pedido_subetapa t WHERE t.estado='VALIDADA';
UPDATE pedido p JOIN demo_objetivo d USING(codigo) JOIN (SELECT id_pedido,ROUND(100*SUM(estado='VALIDADA')/COUNT(*),2) AS pct FROM pedido_subetapa GROUP BY id_pedido) v USING(id_pedido)
SET p.id_area_actual=d.area_obj,p.estado=d.estado_obj,p.avance_pct=v.pct;
INSERT INTO pedido_avance(id_pedido,id_area,avance_pct,observacion,id_usuario)
SELECT p.id_pedido,p.id_area_actual,p.avance_pct,'Estado inicial simulado de la ruta detallada',@plan FROM pedido p JOIN demo_objetivo d USING(codigo);
INSERT INTO notificacion(id_usuario,id_pedido,mensaje)
SELECT 3,id_pedido,'Ensamblaje listo para validación' FROM pedido WHERE codigo='PED-DEMO-0001';
INSERT INTO incidencia(id_usuario,id_tipo,id_pedido,descripcion,estado)
SELECT (SELECT MIN(id_usuario) FROM usuario_app WHERE id_area=3 AND perfil='OPERARIO' AND activo),(SELECT id_tipo FROM tipo_incidencia WHERE nombre='Falla de máquina'),id_pedido,'Incidencia simulada del área de corte; requiere revisión humana antes de continuar.','DERIVADA' FROM pedido WHERE codigo='PED-DEMO-0004';
DROP TEMPORARY TABLE demo_objetivo;
SET @tdv_actor_id=NULL; SET @plan=NULL;

-- INTEGRACIÓN: crear una cuenta de servicio MySQL LOCAL de mínimo privilegio
-- con contraseña fuera de este SQL. No conectar el navegador directamente a MySQL.
-- El backend verifica scrypt y sesiones, registra accesos, y obtiene p_actor de
-- la sesión validada; jamás acepta p_actor del JSON del cliente.
-- Conceder SELECT a las vistas necesarias, lectura de usuario_app/credencial_app
-- solo al servicio, INSERT en acceso_app, y operaciones de sesión y credenciales
-- limitadas. Conceder EXECUTE solo a los procedimientos de negocio requeridos,
-- NO a sp_auditar. No conceder modificación directa de auditoria ni cabeza.
-- No se crean cuentas de servidor ni se ejecutan GRANT globales automáticamente.
-- Los registros de auditoría son verificables, no invulnerables a un DBA.
-- Consultas de comprobación (solo lectura).
SELECT perfil,COUNT(*) AS cuentas,SUM(activo) AS activas FROM usuario_app GROUP BY perfil;
SELECT a.nombre,COUNT(s.id_subetapa) AS minietapas FROM area a LEFT JOIN subetapa s USING(id_area) GROUP BY a.id_area,a.nombre ORDER BY MIN(a.orden_proceso);
SELECT codigo,area_actual,avance_pct,estado FROM v_pedido_estado WHERE modo_seguimiento='SUBETAPA' ORDER BY codigo;
SELECT codigo,area,subetapa,operario,estado_asignacion FROM v_mis_labores WHERE codigo='PED-DEMO-0001' AND area='Costura' ORDER BY secuencia,operario;
CALL sp_verificar_auditoria();

-- Controles adicionales del conjunto inicial.
SELECT COUNT(*) AS administradores FROM usuario_app WHERE perfil='ADMINISTRADOR';
SELECT a.nombre,SUM(u.perfil='OPERARIO' AND u.activo) AS operarios_activos,SUM(u.perfil='SUPERVISOR' AND u.activo) AS supervisores_activos FROM area a LEFT JOIN usuario_app u USING(id_area) WHERE a.es_productiva GROUP BY a.id_area,a.nombre ORDER BY MIN(a.orden_proceso);
SELECT COUNT(*) AS minietapas_sin_operario FROM subetapa s WHERE NOT EXISTS(SELECT 1 FROM usuario_subetapa h JOIN usuario_app u USING(id_usuario) WHERE h.id_subetapa=s.id_subetapa AND h.habilitado AND u.activo AND u.perfil='OPERARIO');
SELECT COUNT(*) AS rutas_inconsistentes FROM pedido p JOIN (SELECT id_pedido,ROUND(100*SUM(estado='VALIDADA')/COUNT(*),2) AS pct FROM pedido_subetapa GROUP BY id_pedido) x USING(id_pedido) WHERE p.avance_pct<>x.pct OR (p.estado='DESPACHADO' AND x.pct<>100);


USE asistente_textil;
-- FIN. Comprobar: CALL asistente_textil.sp_verificar_auditoria(); y CALL tdv_connect.sp_verificar_auditoria();
