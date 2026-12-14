package pe.trimeeger.tdv.config;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import pe.trimeeger.tdv.security.DiagnosticoBd;

/** Al arrancar, prueba la conexión y la API de la BD y deja un mensaje claro en la consola. */
@Component
@ConditionalOnProperty(name = "tdv.verificar-bd", havingValue = "true", matchIfMissing = true)
public class VerificacionBd {

    private static final Logger log = LoggerFactory.getLogger(VerificacionBd.class);

    private final JdbcTemplate jdbc;
    private final String url;
    private final String usuario;

    public VerificacionBd(JdbcTemplate jdbc, @Value("${spring.datasource.url}") String url,
                          @Value("${spring.datasource.username}") String usuario) {
        this.jdbc = jdbc;
        this.url = url;
        this.usuario = usuario;
    }

    @EventListener(ApplicationReadyEvent.class)
    public void verificar() {
        try {
            String version = jdbc.queryForObject("SELECT VERSION()", String.class);
            jdbc.queryForList("CALL sp_web_credencial('FOTOCHECK', 'TDV-000000')");
            log.info("BD OK: {} con la cuenta {} ({}). Abre http://localhost:8080", version, usuario, url);
        } catch (DataAccessException e) {
            log.error("""

                    ==================== PROBLEMA CON LA BASE DE DATOS ====================
                    URL: {}   Cuenta: {}
                    {}
                    Detalle técnico: {}
                    =======================================================================""",
                    url, usuario, DiagnosticoBd.mensaje(e), e.getMostSpecificCause() == null ? e.getMessage() : e.getMostSpecificCause().getMessage());
        }
    }
}
