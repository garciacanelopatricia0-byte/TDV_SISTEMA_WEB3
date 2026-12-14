package pe.trimeeger.tdv;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import pe.trimeeger.tdv.repo.TdvRepository;
import pe.trimeeger.tdv.repo.TdvRepository.Credencial;
import pe.trimeeger.tdv.repo.TdvRepository.Lectura;
import pe.trimeeger.tdv.repo.TdvRepository.Resultado;
import pe.trimeeger.tdv.repo.TdvRepository.Metodo;

import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.hamcrest.Matchers.containsString;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

/**
 * Pruebas del login por fotocheck / contraseña y de la API, con la BD simulada (Mockito).
 * Las pruebas contra MySQL real están en pruebas/pruebas_integracion.sh.
 */
@SpringBootTest
@AutoConfigureMockMvc
class LoginYApiTests {

    @Autowired MockMvc mvc;
    @Autowired PasswordEncoder encoder;
    @MockitoBean TdvRepository repo;

    Credencial maria;

    @BeforeEach
    void datos() {
        maria = new Credencial(2, "TDV-000102", "operario.costura@textil-demo.pe", "mhuaman", "María Huamán",
                "OPERARIO", "Costura", true, encoder.encode("Tdv#2026"), 0);
        when(repo.buscarCredencial(Metodo.FOTOCHECK, "TDV-000102")).thenReturn(Optional.of(maria));
        when(repo.buscarCredencial(Metodo.PASSWORD, "mhuaman")).thenReturn(Optional.of(maria));
        when(repo.buscarCredencial(any(), eq("NO-EXISTE"))).thenReturn(Optional.empty());
    }

    private MockHttpSession loginFotocheck() throws Exception {
        MvcResult r = mvc.perform(post("/login").with(csrf())
                        .param("metodo", "FOTOCHECK").param("lectura", "LECTOR").param("username", "TDV-000102").param("password", ""))
                .andExpect(redirectedUrl("/app")).andReturn();
        return (MockHttpSession) r.getRequest().getSession(false);
    }

    @Test @DisplayName("P01 La pantalla de acceso muestra la prenda, el lector y la marca TDV CONNECT")
    void pantallaLogin() throws Exception {
        mvc.perform(get("/login")).andExpect(status().isOk())
                .andExpect(content().string(containsString("TDV <span>CONNECT</span>")))
                .andExpect(content().string(containsString("id=\"prenda\"")))
                .andExpect(content().string(containsString("name=\"metodo\" value=\"FOTOCHECK\"")))
                .andExpect(content().string(containsString("_csrf")));
    }

    @Test @DisplayName("P02 Sin sesión, el portal redirige al login y la API responde 401")
    void sinSesion() throws Exception {
        mvc.perform(get("/app")).andExpect(status().is3xxRedirection()).andExpect(redirectedUrlPattern("**/login"));
        mvc.perform(get("/api/ordenes")).andExpect(status().isUnauthorized());
    }

    @Test @DisplayName("P03 Fotocheck leído con lector: ingresa al portal y registra ACEPTADO / LECTOR")
    void fotocheckValido() throws Exception {
        MockHttpSession s = loginFotocheck();
        verify(repo).registrarAcceso(eq(Lectura.LECTOR), eq("TDV-000102"), eq(Resultado.ACEPTADO), isNull(), any(), any());
        mvc.perform(get("/app").session(s)).andExpect(status().isOk())
                .andExpect(content().string(containsString("María Huamán")))
                .andExpect(content().string(containsString("Asistente IA")));
    }

    @Test @DisplayName("P04 Fotocheck no registrado: vuelve al login con mensaje y registra RECHAZADO")
    void fotocheckInvalido() throws Exception {
        MvcResult r = mvc.perform(post("/login").with(csrf()).param("metodo", "FOTOCHECK").param("username", "NO-EXISTE"))
                .andExpect(redirectedUrl("/login?error&modo=fotocheck")).andReturn();
        verify(repo).registrarAcceso(eq(Lectura.MANUAL), eq("NO-EXISTE"), eq(Resultado.RECHAZADO),
                contains("no registrado"), any(), any());
        mvc.perform(get("/login?error&modo=fotocheck").session((MockHttpSession) r.getRequest().getSession(false)))
                .andExpect(content().string(containsString("Fotocheck no registrado")));
    }

    @Test @DisplayName("P05 Código con caracteres no permitidos se rechaza sin consultar la BD")
    void formatoInvalido() throws Exception {
        mvc.perform(post("/login").with(csrf()).param("metodo", "FOTOCHECK").param("username", "' OR 1=1 --"))
                .andExpect(redirectedUrl("/login?error&modo=fotocheck"));
        verify(repo, never()).buscarCredencial(any(), eq("' OR 1=1 --"));
    }

    @Test @DisplayName("P06 Usuario y contraseña correctos ingresan; contraseña incorrecta no")
    void password() throws Exception {
        mvc.perform(post("/login").with(csrf()).param("metodo", "PASSWORD").param("username", "mhuaman").param("password", "Tdv#2026"))
                .andExpect(redirectedUrl("/app"));
        mvc.perform(post("/login").with(csrf()).param("metodo", "PASSWORD").param("username", "mhuaman").param("password", "otra-clave"))
                .andExpect(redirectedUrl("/login?error&modo=password"));
    }

    @Test @DisplayName("P07 Con el fotocheck NO se puede entrar usando el método contraseña sin clave")
    void fotocheckNoSirveComoUsuario() throws Exception {
        when(repo.buscarCredencial(Metodo.PASSWORD, "TDV-000102")).thenReturn(Optional.empty());
        mvc.perform(post("/login").with(csrf()).param("metodo", "PASSWORD").param("username", "TDV-000102").param("password", ""))
                .andExpect(redirectedUrl("/login?error&modo=password"));
    }

    @Test @DisplayName("P08 Trabajador inactivo o con 5 fallos recientes queda bloqueado")
    void inactivoYBloqueado() throws Exception {
        when(repo.buscarCredencial(Metodo.FOTOCHECK, "TDV-000909")).thenReturn(Optional.of(new Credencial(9, "TDV-000909",
                "x@textil-demo.pe", "x", "X", "OPERARIO", "Corte", false, null, 0)));
        when(repo.buscarCredencial(Metodo.FOTOCHECK, "TDV-000908")).thenReturn(Optional.of(new Credencial(8, "TDV-000908",
                null, "y", "Y", "OPERARIO", "Corte", true, null, 5)));
        mvc.perform(post("/login").with(csrf()).param("metodo", "FOTOCHECK").param("username", "TDV-000909"))
                .andExpect(redirectedUrl("/login?error&modo=fotocheck"));
        verify(repo).registrarAcceso(any(), eq("TDV-000909"), eq(Resultado.RECHAZADO), contains("inactivo"), any(), any());
        mvc.perform(post("/login").with(csrf()).param("metodo", "FOTOCHECK").param("username", "TDV-000908"))
                .andExpect(redirectedUrl("/login?error&modo=fotocheck"));
        verify(repo).registrarAcceso(any(), eq("TDV-000908"), eq(Resultado.RECHAZADO), contains("intentos"), any(), any());
    }

    @Test @DisplayName("P09 El login sin token CSRF se rechaza")
    void sinCsrf() throws Exception {
        mvc.perform(post("/login").param("metodo", "FOTOCHECK").param("username", "TDV-000102"))
                .andExpect(status().isForbidden());
    }

    @Test @DisplayName("P10 Si la auditoría falla, no se permite el ingreso (RN01)")
    void sinAuditoriaNoHayAcceso() throws Exception {
        doThrow(new RuntimeException("BD caída")).when(repo)
                .registrarAcceso(any(), any(), eq(Resultado.ACEPTADO), any(), any(), any());
        mvc.perform(post("/login").with(csrf()).param("metodo", "FOTOCHECK").param("username", "TDV-000102"))
                .andExpect(redirectedUrl("/login?error"));
    }

    @Test @DisplayName("P11 La API usa siempre el fotocheck del trabajador autenticado")
    void apiOrdenes() throws Exception {
        when(repo.misOrdenes("TDV-000102")).thenReturn(List.of(Map.of("codigo", "PED-2026-0101", "cliente", "Reservado")));
        mvc.perform(get("/api/ordenes").session(loginFotocheck()))
                .andExpect(status().isOk()).andExpect(jsonPath("$[0].codigo").value("PED-2026-0101"))
                .andExpect(jsonPath("$[0].cliente").value("Reservado"));
    }

    @Test @DisplayName("P12 Incidencia: valida tipo y descripción; registra con el fotocheck de la sesión")
    void incidencia() throws Exception {
        MockHttpSession s = loginFotocheck();
        mvc.perform(post("/api/incidencias").session(s).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idTipo\":2,\"descripcion\":\"corto\"}"))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.error").value(containsString("entre 10 y 500")));
        when(repo.registrarIncidencia(eq("TDV-000102"), eq(2), eq("PED-2026-0101"), anyString()))
                .thenReturn(Map.of("id_incidencia", 1, "responsable", "Jefe de Tintorería"));
        mvc.perform(post("/api/incidencias").session(s).with(csrf()).contentType(MediaType.APPLICATION_JSON)
                        .content("{\"idTipo\":2,\"codigoPedido\":\"PED-2026-0101\",\"descripcion\":\"El tono del lote 3 sale más claro\"}"))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.responsable").value("Jefe de Tintorería"));
    }

    @Test @DisplayName("P13 Seguimiento rechaza códigos con caracteres no permitidos")
    void seguimientoInvalido() throws Exception {
        mvc.perform(get("/api/seguimiento/PED;DROP").session(loginFotocheck()))
                .andExpect(status().isBadRequest());
    }

    @Test @DisplayName("P14 Cerrar sesión registra SALIDA y vuelve al login")
    void logout() throws Exception {
        MockHttpSession s = loginFotocheck();
        mvc.perform(post("/logout").session(s).with(csrf())).andExpect(redirectedUrl("/login?logout"));
        verify(repo).registrarAcceso(eq(Lectura.LECTOR), eq("TDV-000102"), eq(Resultado.SALIDA), isNull(), any(), isNull());
    }

    @Test @DisplayName("P16 Trabajador sin correo entra con su fotocheck por cámara")
    void sinCorreo() throws Exception {
        when(repo.buscarCredencial(Metodo.FOTOCHECK, "TDV-000104")).thenReturn(Optional.of(new Credencial(6, "TDV-000104",
                null, null, "Pedro Mendoza", "OPERARIO", "Costura", true, null, 0)));
        mvc.perform(post("/login").with(csrf()).param("metodo", "FOTOCHECK").param("lectura", "CAMARA").param("username", "tdv-000104"))
                .andExpect(redirectedUrl("/app"));
        verify(repo).registrarAcceso(eq(Lectura.CAMARA), eq("TDV-000104"), eq(Resultado.ACEPTADO), isNull(), any(), any());
    }

    @Test @DisplayName("P15 Los fotochecks de demostración generan códigos de barras PNG")
    void barras() throws Exception {
        mvc.perform(get("/fotocheck/TDV-000102.png")).andExpect(status().isOk())
                .andExpect(content().contentType(MediaType.IMAGE_PNG));
        mvc.perform(get("/demo/fotochecks")).andExpect(status().isOk())
                .andExpect(content().string(containsString("TDV-000202")));
    }
}
