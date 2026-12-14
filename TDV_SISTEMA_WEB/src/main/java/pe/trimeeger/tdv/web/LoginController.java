package pe.trimeeger.tdv.web;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.authentication.AnonymousAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import pe.trimeeger.tdv.security.AccesoAuditoriaHandlers;
import pe.trimeeger.tdv.security.Trabajador;

@Controller
public class LoginController {

    private final boolean demo;

    public LoginController(@Value("${tdv.demo.fotochecks:false}") boolean demo) {
        this.demo = demo;
    }

    @GetMapping("/")
    public String raiz() {
        return "redirect:/app";
    }

    @GetMapping("/login")
    public String login(Authentication auth, HttpSession session, Model model,
                        HttpServletRequest req,
                        @RequestParam(defaultValue = "fotocheck") String modo) {
        if (auth != null && !(auth instanceof AnonymousAuthenticationToken) && auth.isAuthenticated()) {
            return "redirect:/app";
        }
        if (req.getParameterMap().containsKey("error")) {
            Object msg = session.getAttribute(AccesoAuditoriaHandlers.ERROR_SESION);
            session.removeAttribute(AccesoAuditoriaHandlers.ERROR_SESION);
            model.addAttribute("errorMsg", msg != null ? msg : "No se pudo iniciar sesión");
        }
        model.addAttribute("logout", req.getParameterMap().containsKey("logout"));
        model.addAttribute("modo", "password".equals(modo) ? "password" : "fotocheck");
        model.addAttribute("demo", demo);
        return "login";
    }

    @GetMapping("/app")
    public String app(Authentication auth, Model model) {
        model.addAttribute("t", (Trabajador) auth.getPrincipal());
        return "app";
    }
}
