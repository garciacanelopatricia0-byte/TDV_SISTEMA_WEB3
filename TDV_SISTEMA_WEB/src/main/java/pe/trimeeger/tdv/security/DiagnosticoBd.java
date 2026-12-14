package pe.trimeeger.tdv.security;

import java.sql.SQLException;

/**
 * Traduce los errores de conexión a la BD a un mensaje claro en español.
 * Ayuda a detectar los problemas típicos de XAMPP/MariaDB: puerto, servicio apagado,
 * cuenta anónima que bloquea a svc_springboot o script no importado.
 */
public final class DiagnosticoBd {

    private DiagnosticoBd() { }

    public static String mensaje(Throwable e) {
        String todo = cadena(e).toLowerCase();
        if (todo.contains("access denied")) {
            return "Acceso denegado a la base de datos. 1) Revisa que el puerto de DB_URL sea el que muestra el panel de XAMPP "
                 + "para MySQL (otro puerto puede ser otro servidor). 2) Importa sql/03_arreglo_xampp_cuenta_svc_springboot.sql con root.";
        }
        if (todo.contains("communications link failure") || todo.contains("connection refused")
                || todo.contains("connect timed out") || todo.contains("is not available")) {
            return "No hay conexión con la base de datos. Revisa que MySQL/MariaDB de XAMPP esté encendido "
                 + "y que DB_URL use el puerto que muestra el panel de XAMPP para MySQL (normalmente 3306).";
        }
        if (todo.contains("unknown database")) {
            return "No existe la base asistente_textil. Importa asistente_textil_mariadb.sql y luego el script del login.";
        }
        if (todo.contains("does not exist") || todo.contains("execute command denied")) {
            return "Falta un procedimiento o permiso de la app. Importa 02_login_fotocheck_springboot_mariadb.sql "
                 + "después de asistente_textil_mariadb.sql.";
        }
        return "Servicio no disponible. Intenta en unos minutos.";
    }

    private static String cadena(Throwable e) {
        StringBuilder sb = new StringBuilder();
        for (Throwable t = e; t != null && sb.length() < 4000; t = t.getCause()) {
            sb.append(t.getMessage()).append(' ');
            if (t instanceof SQLException sql && sql.getNextException() != null) sb.append(sql.getNextException().getMessage());
        }
        return sb.toString();
    }
}
