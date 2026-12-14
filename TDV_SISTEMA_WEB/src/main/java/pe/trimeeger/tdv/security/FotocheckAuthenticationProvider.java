package pe.trimeeger.tdv.security;

import org.springframework.security.authentication.AuthenticationProvider;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.DisabledException;
import org.springframework.security.authentication.InternalAuthenticationServiceException;
import org.springframework.security.authentication.LockedException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.AuthenticationException;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import pe.trimeeger.tdv.repo.TdvRepository;
import pe.trimeeger.tdv.repo.TdvRepository.Credencial;
import pe.trimeeger.tdv.repo.TdvRepository.Metodo;

import java.util.List;
import java.util.regex.Pattern;

/**
 * Autentica al trabajador de dos formas:
 *  - FOTOCHECK: el lector de código de barras (o la cámara) envía el código impreso en el fotocheck.
 *  - PASSWORD : usuario o correo + contraseña (respaldo si el fotocheck está dañado o no hay lector).
 */
@Component
public class FotocheckAuthenticationProvider implements AuthenticationProvider {

    public static final int MAX_FALLOS = 5;
    private static final Pattern FORMATO_FOTOCHECK = Pattern.compile("^[A-Za-z0-9-]{4,20}$");

    private final TdvRepository repo;
    private final PasswordEncoder encoder;

    public FotocheckAuthenticationProvider(TdvRepository repo, PasswordEncoder encoder) {
        this.repo = repo;
        this.encoder = encoder;
    }

    @Override
    public Authentication authenticate(Authentication auth) throws AuthenticationException {
        LoginDetails det = auth.getDetails() instanceof LoginDetails d ? d : null;
        Metodo metodo = det != null ? det.metodo() : Metodo.PASSWORD;
        String identificador = auth.getName() == null ? "" : auth.getName().trim();
        String clave = auth.getCredentials() == null ? "" : auth.getCredentials().toString();

        if (identificador.isEmpty()) {
            throw new BadCredentialsException(metodo == Metodo.FOTOCHECK
                    ? "Escanea tu fotocheck o escribe su código" : "Ingresa tu usuario o correo");
        }
        if (metodo == Metodo.FOTOCHECK && !FORMATO_FOTOCHECK.matcher(identificador).matches()) {
            throw new BadCredentialsException("El código leído no tiene formato de fotocheck");
        }
        if (metodo == Metodo.FOTOCHECK) identificador = identificador.toUpperCase();

        Credencial c;
        try {
            c = repo.buscarCredencial(metodo, identificador).orElse(null);
        } catch (RuntimeException e) {
            throw new InternalAuthenticationServiceException(DiagnosticoBd.mensaje(e), e);
        }

        if (c == null) {
            throw new BadCredentialsException(metodo == Metodo.FOTOCHECK
                    ? "Fotocheck no registrado. Acude a Recursos Humanos."
                    : "Usuario o contraseña incorrectos");
        }
        if (!c.activo()) {
            throw new DisabledException("Tu usuario está inactivo. Acude a Recursos Humanos.");
        }
        if (c.fallosRecientes() >= MAX_FALLOS) {
            throw new LockedException("Demasiados intentos fallidos. Espera 15 minutos o acude a tu supervisor.");
        }
        if (metodo == Metodo.PASSWORD
                && (c.passwordHash() == null || !encoder.matches(clave, c.passwordHash()))) {
            throw new BadCredentialsException("Usuario o contraseña incorrectos");
        }

        Trabajador t = new Trabajador(c.idUsuario(), c.codigoFotocheck(), c.email(), c.usuario(),
                c.nombre(), c.perfil(), c.area(), det != null ? det.lectura().name() : "PASSWORD");
        UsernamePasswordAuthenticationToken ok = UsernamePasswordAuthenticationToken.authenticated(
                t, null, List.of(new SimpleGrantedAuthority("ROLE_" + c.perfil())));
        ok.setDetails(auth.getDetails());
        return ok;
    }

    @Override
    public boolean supports(Class<?> type) {
        return UsernamePasswordAuthenticationToken.class.isAssignableFrom(type);
    }
}
