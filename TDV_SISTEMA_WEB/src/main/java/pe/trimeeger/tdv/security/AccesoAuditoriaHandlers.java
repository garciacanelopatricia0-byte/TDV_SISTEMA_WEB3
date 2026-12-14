package pe.trimeeger.tdv.security;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.AuthenticationException;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.authentication.AuthenticationFailureHandler;
import org.springframework.security.web.authentication.AuthenticationSuccessHandler;
import org.springframework.security.web.authentication.logout.LogoutHandler;
import org.springframework.stereotype.Component;
import org.springframework.web.util.UriComponentsBuilder;
import pe.trimeeger.tdv.repo.TdvRepository;
import pe.trimeeger.tdv.repo.TdvRepository.Lectura;
import pe.trimeeger.tdv.repo.TdvRepository.Resultado;

import java.io.IOException;

/**
 * Registra en la BD (tabla acceso_app, auditada con hash SHA-256 encadenado)
 * cada ingreso exitoso, cada intento fallido y cada salida.
 */
@Component
public class AccesoAuditoriaHandlers implements AuthenticationSuccessHandler, AuthenticationFailureHandler, LogoutHandler {

    public static final String ERROR_SESION = "TDV_LOGIN_ERROR";
    private static final Logger log = LoggerFactory.getLogger(AccesoAuditoriaHandlers.class);

    private final TdvRepository repo;

    public AccesoAuditoriaHandlers(TdvRepository repo) {
        this.repo = repo;
    }

    @Override
    public void onAuthenticationSuccess(HttpServletRequest req, HttpServletResponse res, Authentication auth) throws IOException {
        Trabajador t = (Trabajador) auth.getPrincipal();
        LoginDetails d = LoginDetails.de(req);
        try {
            repo.registrarAcceso(d.lectura(), t.codigoFotocheck(), Resultado.ACEPTADO, null, d.ip(), d.agente());
        } catch (RuntimeException e) {
            // RN01: sin trazabilidad no hay acceso.
            log.error("No se pudo registrar el acceso de {}", t.codigoFotocheck(), e);
            SecurityContextHolder.clearContext();
            if (req.getSession(false) != null) req.getSession(false).invalidate();
            req.getSession(true).setAttribute(ERROR_SESION, "No se pudo registrar tu acceso. Intenta nuevamente.");
            res.sendRedirect(req.getContextPath() + "/login?error");
            return;
        }
        res.sendRedirect(req.getContextPath() + "/app");
    }

    @Override
    public void onAuthenticationFailure(HttpServletRequest req, HttpServletResponse res, AuthenticationException ex) throws IOException {
        LoginDetails d = LoginDetails.de(req);
        String ident = req.getParameter("username") == null ? "" : req.getParameter("username").trim();
        if (!ident.isEmpty()) {
            try {
                repo.registrarAcceso(d.lectura(), ident, Resultado.RECHAZADO, recortar(ex.getMessage()), d.ip(), d.agente());
            } catch (RuntimeException e) {
                log.warn("No se pudo registrar el intento fallido de {}", ident, e);
            }
        }
        req.getSession(true).setAttribute(ERROR_SESION, ex.getMessage());
        String url = UriComponentsBuilder.fromPath(req.getContextPath() + "/login")
                .queryParam("error").queryParam("modo", d.metodo().name().toLowerCase()).toUriString();
        res.sendRedirect(url);
    }

    @Override
    public void logout(HttpServletRequest req, HttpServletResponse res, Authentication auth) {
        if (auth == null || !(auth.getPrincipal() instanceof Trabajador t)) return;
        try {
            repo.registrarAcceso(Lectura.valueOf(t.metodo()), t.codigoFotocheck(), Resultado.SALIDA, null, req.getRemoteAddr(), null);
        } catch (RuntimeException e) {
            log.warn("No se pudo registrar la salida de {}", t.codigoFotocheck(), e);
        }
    }

    private static String recortar(String s) {
        return s == null ? null : s.substring(0, Math.min(120, s.length()));
    }
}
