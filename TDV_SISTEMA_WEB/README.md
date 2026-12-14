# TDV_SISTEMA_WEB · TDV Connect (login por fotocheck + portal del operario, Spring Boot)

> **Pasos rápidos (XAMPP)**
> 1. En phpMyAdmin, entra con root, ve a **Importar** y elige `sql/TDV_SISTEMA_WEB.sql`. Ese único archivo crea todo: la BD `asistente_textil`, el login, las cuentas y los datos. También incluye tu base `tdv_connect` como una BD aparte.
> 2. En IntelliJ: *File → Open* → carpeta `TDV_SISTEMA_WEB`, luego ejecuta `TdvConnectApplication`. En la consola debe salir **"BD OK"**.
> 3. Abre http://localhost:8080 y entra con el fotocheck `TDV-000102`, o con el usuario `mhuaman` y la clave `Tdv#2026`.
>
> Conexión: `127.0.0.1:3306`, usuario `svc_springboot`, contraseña `Svc#Spring2026`. Si el panel de XAMPP muestra otro puerto, cámbialo en `application.properties`.
> Los scripts por separado (02, 03 y versiones MySQL) quedan en `sql/componentes/` solo como referencia.

Hackathon UAI 2026 · Equipo TriMeeger · Categoría II Web Developer · Reto Textil del Valle.

Pantalla de acceso con una **prenda en vitrina** (polo, camiseta o polera) que se ilumina del color elegido.
La tarjeta de acceso toma ese mismo color. El operario entra **escaneando su fotocheck** (código de barras Code 128)
con un lector USB/Bluetooth o con la cámara. Como respaldo puede usar usuario y contraseña.
Después pasa a su espacio de trabajo con 6 módulos: Inicio, Mis órdenes, Procedimientos, Seguimiento, Incidencias y Asistente IA.

## Requisitos
- Java 17 o superior y Maven 3.9 o superior
- MySQL 8.0 con la BD `asistente_textil`

## 1. Base de datos (una sola vez, con root en MySQL Workbench o consola)
1. Ejecuta `asistente_textil.sql` (la BD con auditoría que ya entregamos, versión con `codigo_fotocheck` y la tabla `acceso_app`).
   Es la misma BD que usa la app de Google Apps Script: las dos apps comparten usuarios, pedidos y la bitácora de accesos.
2. Ejecuta **`sql/02_login_fotocheck_springboot.sql`**. Este script agrega:
   - en `usuario_app` las columnas `usuario` y `password_hash` (BCrypt) para el acceso de respaldo. El fotocheck ya existe en la BD;
   - en `acceso_app` el método `PASSWORD`, el resultado `SALIDA` y las columnas `motivo`, `ip` y `agente`. Cada acceso queda auditado con hash SHA-256 encadenado;
   - el origen `SPRING_BOOT` en la auditoría;
   - 4 procedimientos `sp_web_*` (credencial, registrar acceso, línea de tiempo y mis accesos). Los módulos usan los mismos `sp_app_*` que la app de Apps Script;
   - la cuenta `svc_springboot`, que solo tiene EXECUTE y no ve tablas.

## 1-B. Si usas XAMPP (MariaDB)
1. En phpMyAdmin, pestaña **Importar**, importa en este orden: `asistente_textil_mariadb.sql` y luego `sql/02_login_fotocheck_springboot_mariadb.sql`.
2. Si ya los habías importado antes de esta versión, importa también **`sql/03_arreglo_xampp_cuenta_svc_springboot.sql`**.
   XAMPP trae una cuenta anónima en `localhost` que bloquea a `svc_springboot` con el error "Access denied". Este script lo corrige y se puede repetir.
3. **Revisa el puerto** en el panel de XAMPP, en la columna *Port(s)* de la fila MySQL (normalmente 3306). La app usa `127.0.0.1:3306`; si tu panel muestra otro puerto, cámbialo en `application.properties`.
   Si tienes además MySQL Workbench o MySQL 8 instalado, ese suele estar en otro puerto (3307 u otro) y **no** tiene la base importada por phpMyAdmin.
4. La app entra con `svc_springboot` / `Svc#Spring2026`. Usa `root` solo como prueba: con root la auditoría no guarda qué trabajador ingresó.

**Abrir en IntelliJ:** *File → Open* y elige la carpeta (o el `pom.xml`). Después ejecuta `TdvConnectApplication`.
Al arrancar, la consola muestra **"BD OK"**. Si en su lugar aparece **"PROBLEMA CON LA BASE DE DATOS"**, el mismo mensaje dice qué falta revisar: puerto, XAMPP apagado, cuenta anónima o script no importado.
Si el ingreso falla, la pantalla de acceso también muestra ese motivo.

## 2. Ejecutar
```bash
./mvnw spring-boot:run          # Windows: mvnw.cmd spring-boot:run  (no necesitas instalar Maven)
# o bien, sin compilar:
java -jar dist/tdv-connect.jar
```
Abre http://localhost:8080. El servidor muestra el login con la prenda; ingresa con un fotocheck de la tabla de abajo. Por defecto la app se conecta a `127.0.0.1:3306`. Si tu servidor usa otro puerto, define estas variables de entorno:
`DB_URL`, `DB_USER` y `DB_PASS`. Por ejemplo: `DB_URL=jdbc:mysql://127.0.0.1:3307/asistente_textil`.

## 3. Usuarios de demostración (datos simulados)
| Fotocheck | Usuario | Nombre | Perfil | Área |
|---|---|---|---|---|
| TDV-000101 | cquispe | Carlos Quispe | OPERARIO | Tintorería |
| TDV-000102 | mhuaman | María Huamán | OPERARIO | Costura |
| TDV-000103 | lcahua | Luis Cahua | OPERARIO | Tejeduría |
| TDV-000201 | rtasayco | Rosa Tasayco | SUPERVISOR | Costura |
| TDV-000202 | jpachas | Jorge Pachas | SUPERVISOR | Corte |
| TDV-000104 | (sin usuario) | Pedro Mendoza | OPERARIO | Costura |

La contraseña de respaldo es `Tdv#2026` para los que tienen usuario.
Cualquier trabajador activo de la BD (50 en total) puede entrar con su fotocheck, aunque no tenga correo ni usuario.
En **http://localhost:8080/demo/fotochecks** hay fotochecks y hojas de pedido con código de barras listos para escanear o imprimir.
En producción esta página se apaga con `TDV_DEMO=false`.

## 4. Cómo se escanea
- **Lector USB/Bluetooth.** El lector funciona como un teclado: deja el cursor en "Código del fotocheck" y pasa el fotocheck. El sistema detecta la ráfaga de teclas y el Enter, y entra solo.
- **Cámara.** Pulsa "Escanear con la cámara". Usa el detector nativo del navegador o ZXing, que va incluido como WebJar y no depende de un CDN.
  Los navegadores solo abren la cámara en `https://` o en `localhost`. Para usar el celular en la red local hace falta servir la app por HTTPS.

## 5. Seguridad y trazabilidad
- Usa Spring Security con un proveedor propio (`FotocheckAuthenticationProvider`), CSRF activo, contraseñas BCrypt, sesión de 30 minutos y cambio de id de sesión al ingresar.
- Cada ingreso aceptado, rechazado y cada salida se guarda en `acceso_app`, con la forma de lectura (CAMARA, LECTOR, MANUAL o PASSWORD), IP y navegador, y se audita con origen `SPRING_BOOT`.
  Si la auditoría falla, el ingreso no se permite (RN01).
- Tras 5 intentos fallidos en 15 minutos el usuario queda bloqueado temporalmente.
- RNF02: el operario ve "Reservado" en lugar del cliente; el supervisor sí lo ve.
- La app no consulta tablas directamente: solo llama a procedimientos almacenados (mínimo privilegio).
- Limitación conocida: un código de barras se puede copiar. En producción se recomienda fotocheck + PIN, o fotocheck en un lector de planta registrado.

## 6. Pruebas
- `mvn test`: 16 pruebas automáticas (P01–P16) de login, bloqueo, CSRF, auditoría obligatoria, API y validaciones. Usan la BD simulada con Mockito.
- `pruebas/pruebas_integracion.sh`: 23 verificaciones contra la app levantada y MySQL real (requiere bash y curl). El resultado está en `pruebas/evidencias_integracion.txt`.
- La carpeta `capturas/` tiene las pantallas: login con 3 prendas y colores, error, versión móvil y los 6 módulos.

## Estructura
```
sql/02_login_fotocheck_springboot.sql   extensión de la BD
src/main/java/pe/trimeeger/tdv/
  config/SecurityConfig.java            cadena de seguridad
  security/                             proveedor fotocheck/contraseña, handlers de auditoría
  repo/                                 acceso JDBC a los procedimientos sp_web_* / sp_app_*
  web/                                  login, portal, API REST /api/*, fotochecks demo
src/main/resources/templates/           login.html (prenda), app.html (portal), fotochecks.html
src/main/resources/static/              css/app.css, js/app.js, js/escaner.js, img/logo.svg
```

## API REST (requiere sesión)
| Método | Ruta | Uso |
|---|---|---|
| GET | /api/resumen | indicadores de Inicio |
| GET | /api/ordenes | Mis órdenes |
| GET | /api/procedimientos | procedimientos vigentes |
| GET | /api/seguimiento/{codigo} | estado y línea de tiempo del pedido |
| GET/POST | /api/incidencias | listar / reportar (JSON `idTipo`, `codigoPedido`, `descripcion`) |
| GET | /api/incidencias/tipos | tipos de incidencia |
| POST | /api/asistente | pregunta en lenguaje natural (`pregunta`) |
| GET | /api/accesos | mis últimos accesos |
