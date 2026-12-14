package pe.trimeeger.tdv.web;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.validation.FieldError;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.method.annotation.HandlerMethodValidationException;
import pe.trimeeger.tdv.repo.TdvRepository;
import pe.trimeeger.tdv.security.Trabajador;

import java.sql.SQLException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** API REST de los módulos del operario. Siempre actúa con el fotocheck del trabajador autenticado. */
@RestController
@RequestMapping("/api")
@Validated
public class ApiController {

    private static final Logger log = LoggerFactory.getLogger(ApiController.class);
    private static final String CODIGO = "^[A-Za-z0-9-]{3,20}$";

    private final TdvRepository repo;

    public ApiController(TdvRepository repo) {
        this.repo = repo;
    }

    @GetMapping("/yo")
    public Trabajador yo(@AuthenticationPrincipal Trabajador t) {
        return t;
    }

    @GetMapping("/resumen")
    public Map<String, Object> resumen(@AuthenticationPrincipal Trabajador t) {
        return repo.resumen(t.codigoFotocheck());
    }

    @GetMapping("/ordenes")
    public List<Map<String, Object>> ordenes(@AuthenticationPrincipal Trabajador t) {
        return repo.misOrdenes(t.codigoFotocheck());
    }

    @GetMapping("/procedimientos")
    public List<Map<String, Object>> procedimientos(@AuthenticationPrincipal Trabajador t) {
        return repo.procedimientos(t.codigoFotocheck());
    }

    @GetMapping("/seguimiento/{codigo}")
    public Map<String, Object> seguimiento(@AuthenticationPrincipal Trabajador t,
                                           @PathVariable @Pattern(regexp = CODIGO, message = "Código de pedido no válido") String codigo) {
        Map<String, Object> r = new LinkedHashMap<>();
        r.put("pedido", repo.consultarPedido(t.codigoFotocheck(), codigo));
        r.put("etapas", repo.avancePedido(t.codigoFotocheck(), codigo));
        return r;
    }

    @GetMapping("/incidencias/tipos")
    public List<Map<String, Object>> tipos() {
        return repo.tiposIncidencia();
    }

    @GetMapping("/incidencias")
    public List<Map<String, Object>> incidencias(@AuthenticationPrincipal Trabajador t) {
        return repo.misIncidencias(t.codigoFotocheck());
    }

    public record NuevaIncidencia(
            @NotNull(message = "Elige el tipo de incidencia") @Positive Integer idTipo,
            @Pattern(regexp = "^$|" + CODIGO, message = "Código de pedido no válido") String codigoPedido,
            @NotBlank(message = "Describe la incidencia")
            @Size(min = 10, max = 500, message = "La descripción debe tener entre 10 y 500 caracteres") String descripcion) { }

    @PostMapping("/incidencias")
    public ResponseEntity<Map<String, Object>> registrar(@AuthenticationPrincipal Trabajador t,
                                                         @Valid @RequestBody NuevaIncidencia in) {
        String ped = in.codigoPedido() == null || in.codigoPedido().isBlank() ? null : in.codigoPedido().trim();
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(repo.registrarIncidencia(t.codigoFotocheck(), in.idTipo(), ped, in.descripcion().trim()));
    }

    public record Pregunta(@NotBlank(message = "Escribe tu pregunta")
                           @Size(max = 500, message = "Máximo 500 caracteres") String pregunta) { }

    @PostMapping("/asistente")
    public Map<String, Object> asistente(@AuthenticationPrincipal Trabajador t, @Valid @RequestBody Pregunta in) {
        return repo.preguntarAsistente(t.codigoFotocheck(), in.pregunta().trim());
    }

    @GetMapping("/accesos")
    public List<Map<String, Object>> accesos(@AuthenticationPrincipal Trabajador t) {
        return repo.misAccesos(t.codigoFotocheck());
    }

    // ---------------- Errores legibles para el operario ----------------

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<Map<String, String>> invalido(MethodArgumentNotValidException e) {
        FieldError f = e.getBindingResult().getFieldError();
        return ResponseEntity.badRequest().body(Map.of("error", f != null ? f.getDefaultMessage() : "Datos no válidos"));
    }

    @ExceptionHandler(HandlerMethodValidationException.class)
    public ResponseEntity<Map<String, String>> invalidoParam(HandlerMethodValidationException e) {
        String msg = e.getAllErrors().isEmpty() ? "Datos no válidos" : e.getAllErrors().get(0).getDefaultMessage();
        return ResponseEntity.badRequest().body(Map.of("error", msg));
    }

    @ExceptionHandler(DataAccessException.class)
    public ResponseEntity<Map<String, String>> bd(DataAccessException e) {
        // Reglas de negocio de la BD (SIGNAL SQLSTATE '45000') se muestran tal cual
        if (e.getMostSpecificCause() instanceof SQLException sql && "45000".equals(sql.getSQLState())) {
            return ResponseEntity.badRequest().body(Map.of("error", sql.getMessage()));
        }
        log.error("Error de base de datos", e);
        return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                .body(Map.of("error", "Servicio no disponible. Intenta en unos minutos."));
    }
}
