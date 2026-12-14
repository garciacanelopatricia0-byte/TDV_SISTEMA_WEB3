package pe.trimeeger.tdv.repo;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Map;
import java.util.Optional;

@Repository
public class JdbcTdvRepository implements TdvRepository {

    private final JdbcTemplate jdbc;

    public JdbcTdvRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    public Optional<Credencial> buscarCredencial(Metodo metodo, String identificador) {
        List<Credencial> filas = jdbc.query("CALL sp_web_credencial(?, ?)", (rs, i) -> new Credencial(
                rs.getLong("id_usuario"), rs.getString("codigo_fotocheck"), rs.getString("email"),
                rs.getString("usuario"), rs.getString("nombre"), rs.getString("perfil"), rs.getString("area"),
                rs.getBoolean("activo"), rs.getString("password_hash"), rs.getInt("fallos_recientes")),
                metodo.name(), identificador);
        return filas.stream().findFirst();
    }

    @Override
    public void registrarAcceso(Lectura lectura, String identificador, Resultado resultado, String motivo, String ip, String agente) {
        jdbc.queryForList("CALL sp_web_registrar_acceso(?, ?, ?, ?, ?, ?)",
                lectura.name(), identificador, resultado.name(), motivo, ip, agente);
    }

    @Override
    public Map<String, Object> resumen(String email) {
        return primera(jdbc.queryForList("CALL sp_app_resumen(?)", email));
    }

    @Override
    public List<Map<String, Object>> misOrdenes(String email) {
        return jdbc.queryForList("CALL sp_app_mis_ordenes(?)", email);
    }

    @Override
    public List<Map<String, Object>> procedimientos(String email) {
        return jdbc.queryForList("CALL sp_app_listar_procedimientos(?)", email);
    }

    @Override
    public Map<String, Object> consultarPedido(String email, String codigo) {
        return primera(jdbc.queryForList("CALL sp_app_consultar_pedido(?, ?)", email, codigo));
    }

    @Override
    public List<Map<String, Object>> avancePedido(String email, String codigo) {
        return jdbc.queryForList("CALL sp_web_avance_pedido(?, ?)", email, codigo);
    }

    @Override
    public List<Map<String, Object>> tiposIncidencia() {
        return jdbc.queryForList("CALL sp_app_listar_tipos_incidencia()");
    }

    @Override
    public Map<String, Object> registrarIncidencia(String email, int idTipo, String codigoPedido, String descripcion) {
        return primera(jdbc.queryForList("CALL sp_app_registrar_incidencia(?, ?, ?, ?)",
                email, idTipo, codigoPedido, descripcion));
    }

    @Override
    public List<Map<String, Object>> misIncidencias(String email) {
        return jdbc.queryForList("CALL sp_app_mis_incidencias(?)", email);
    }

    @Override
    public Map<String, Object> preguntarAsistente(String email, String pregunta) {
        return primera(jdbc.queryForList("CALL sp_app_buscar_procedimiento(?, ?)", email, pregunta));
    }

    @Override
    public List<Map<String, Object>> misAccesos(String email) {
        return jdbc.queryForList("CALL sp_web_mis_accesos(?)", email);
    }

    private static Map<String, Object> primera(List<Map<String, Object>> filas) {
        return filas.isEmpty() ? Map.of() : filas.get(0);
    }
}
