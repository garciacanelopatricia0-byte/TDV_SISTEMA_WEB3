package pe.trimeeger.tdv.repo;

import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * Acceso a la BD asistente_textil. La aplicación NO consulta tablas:
 * solo invoca los procedimientos almacenados sp_web_* / sp_app_* (mínimo privilegio).
 */
public interface TdvRepository {

    enum Metodo { FOTOCHECK, PASSWORD }

    /** Resultado que se guarda en acceso_app (tabla compartida con la app de Apps Script). */
    enum Resultado { ACEPTADO, RECHAZADO, SALIDA }

    /** Cómo se leyó el fotocheck (columna acceso_app.metodo). PASSWORD = usuario y contraseña. */
    enum Lectura { CAMARA, LECTOR, MANUAL, PASSWORD }

    /** Credencial del trabajador por fotocheck o por usuario/correo. */
    Optional<Credencial> buscarCredencial(Metodo metodo, String identificador);

    /** Registra el acceso en acceso_app (queda auditado con hash SHA-256 encadenado). */
    void registrarAcceso(Lectura lectura, String identificador, Resultado resultado, String motivo, String ip, String agente);

    // Los módulos reciben el código de fotocheck (no todo operario tiene correo).
    Map<String, Object> resumen(String fotocheck);

    List<Map<String, Object>> misOrdenes(String email);

    List<Map<String, Object>> procedimientos(String email);

    Map<String, Object> consultarPedido(String email, String codigo);

    List<Map<String, Object>> avancePedido(String email, String codigo);

    List<Map<String, Object>> tiposIncidencia();

    Map<String, Object> registrarIncidencia(String email, int idTipo, String codigoPedido, String descripcion);

    List<Map<String, Object>> misIncidencias(String email);

    Map<String, Object> preguntarAsistente(String email, String pregunta);

    List<Map<String, Object>> misAccesos(String email);

    record Credencial(long idUsuario, String codigoFotocheck, String email, String usuario, String nombre,
                      String perfil, String area, boolean activo, String passwordHash, int fallosRecientes) { }
}
