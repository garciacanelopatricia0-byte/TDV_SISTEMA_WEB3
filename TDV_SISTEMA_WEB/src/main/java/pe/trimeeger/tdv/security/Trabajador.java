package pe.trimeeger.tdv.security;

import java.io.Serializable;
import java.security.Principal;

/** Trabajador autenticado (se guarda en la sesión; nunca incluye el hash de contraseña). */
public record Trabajador(long idUsuario, String codigoFotocheck, String email, String usuario,
                         String nombre, String perfil, String area, String metodo) implements Principal, Serializable {

    /** Identificador del trabajador ante la BD: su código de fotocheck (siempre existe). */
    @Override
    public String getName() {
        return codigoFotocheck;
    }

    public boolean porFotocheck() {
        return !"PASSWORD".equals(metodo);
    }

    public String primerNombre() {
        return nombre == null ? "" : nombre.split(" ")[0];
    }

    public String iniciales() {
        if (nombre == null || nombre.isBlank()) return "?";
        String[] p = nombre.trim().split("\\s+");
        return (p[0].substring(0, 1) + (p.length > 1 ? p[1].substring(0, 1) : "")).toUpperCase();
    }
}
