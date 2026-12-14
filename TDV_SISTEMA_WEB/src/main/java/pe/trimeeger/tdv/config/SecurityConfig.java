package pe.trimeeger.tdv.config;

import java.util.LinkedHashMap;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpStatus;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.HttpStatusEntryPoint;
import org.springframework.security.web.servlet.util.matcher.PathPatternRequestMatcher;
import org.springframework.security.web.AuthenticationEntryPoint;
import org.springframework.security.web.authentication.DelegatingAuthenticationEntryPoint;
import org.springframework.security.web.authentication.LoginUrlAuthenticationEntryPoint;
import org.springframework.security.web.util.matcher.RequestMatcher;
import pe.trimeeger.tdv.security.AccesoAuditoriaHandlers;
import pe.trimeeger.tdv.security.FotocheckAuthenticationProvider;
import pe.trimeeger.tdv.security.LoginDetails;

@Configuration
public class SecurityConfig {

    @Bean
    PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder(10);
    }

    private static AuthenticationEntryPoint entryPoint() {
        LinkedHashMap<RequestMatcher, AuthenticationEntryPoint> map = new LinkedHashMap<>();
        map.put(PathPatternRequestMatcher.withDefaults().matcher("/api/**"), new HttpStatusEntryPoint(HttpStatus.UNAUTHORIZED));
        DelegatingAuthenticationEntryPoint d = new DelegatingAuthenticationEntryPoint(map);
        d.setDefaultEntryPoint(new LoginUrlAuthenticationEntryPoint("/login"));
        return d;
    }

    @Bean
    SecurityFilterChain filterChain(HttpSecurity http, FotocheckAuthenticationProvider provider,
                                    AccesoAuditoriaHandlers handlers) throws Exception {
        http
            .authenticationProvider(provider)
            .authorizeHttpRequests(a -> a
                .requestMatchers("/login", "/css/**", "/js/**", "/img/**", "/webjars/**",
                                 "/demo/**", "/fotocheck/**", "/error", "/favicon.ico").permitAll()
                .anyRequest().authenticated())
            .formLogin(f -> f
                .loginPage("/login")
                .loginProcessingUrl("/login")
                .authenticationDetailsSource(new LoginDetails.Source())
                .successHandler(handlers)
                .failureHandler(handlers)
                .permitAll())
            .logout(l -> l
                .logoutUrl("/logout")
                .addLogoutHandler(handlers)
                .logoutSuccessUrl("/login?logout")
                .deleteCookies("JSESSIONID"))
            // La API devuelve 401 (no redirige) cuando la sesión expiró
            .exceptionHandling(e -> e.authenticationEntryPoint(entryPoint()))
            .sessionManagement(s -> s.sessionFixation(f -> f.changeSessionId()))
            .headers(h -> h
                .frameOptions(fo -> fo.deny())
                .permissionsPolicyHeader(p -> p.policy("camera=(self), microphone=(), geolocation=()")));
        return http.build();
    }
}
