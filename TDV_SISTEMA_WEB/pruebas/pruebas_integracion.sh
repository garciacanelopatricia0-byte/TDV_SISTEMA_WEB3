#!/usr/bin/env bash
# =====================================================================
#  TDV Connect · Pruebas de integración contra la app en ejecución + MySQL real
#  Uso:  BASE=http://localhost:8080 MYSQL_ROOT="mysql -uroot -p" ./pruebas_integracion.sh
#  Requiere: curl, la app levantada y la BD con 02_login_fotocheck_springboot.sql
# =====================================================================
BASE=${BASE:-http://localhost:8080}
MYSQL_ROOT=${MYSQL_ROOT:-"sudo mysql"}   # XAMPP: "C:/xampp/mysql/bin/mysql -uroot -P3306 -h127.0.0.1"
J=$(mktemp); OK=0; FALLA=0
ok(){ echo "  ✔ $1"; OK=$((OK+1)); }
mal(){ echo "  ✘ $1"; FALLA=$((FALLA+1)); }
csrf(){ curl -s -c "$J" -b "$J" "$BASE/login" | grep -o 'name="_csrf" value="[^"]*"' | head -1 | sed 's/.*value="//;s/"//'; }
login(){ # metodo usuario clave [lectura]
  local t; t=$(csrf)
  curl -s -o /dev/null -w '%{redirect_url}' -c "$J" -b "$J" -X POST "$BASE/login" \
    --data-urlencode "_csrf=$t" --data-urlencode "metodo=$1" --data-urlencode "lectura=${4:-MANUAL}" --data-urlencode "username=$2" --data-urlencode "password=$3"
}
echo "== TDV Connect · pruebas de integración ($(date '+%F %T')) =="

echo "I01 Login por fotocheck válido (TDV-000102, lector de código de barras)"
r=$(login FOTOCHECK TDV-000102 "" LECTOR); [[ "$r" == */app ]] && ok "redirige a /app" || mal "redirige a: $r"

echo "I02 Portal y API con la sesión del fotocheck"
curl -s -b "$J" "$BASE/app" | grep -q "María Huamán" && ok "el portal muestra a María Huamán" || mal "portal sin nombre"
o=$(curl -s -b "$J" "$BASE/api/ordenes"); echo "$o" | grep -q '"PED-2026-0101"' && ok "Mis órdenes: $(echo "$o" | grep -o '"codigo":"[^"]*"' | wc -l) pedidos en Costura" || mal "ordenes: $o"
echo "$o" | grep -q '"cliente":"Reservado"' && ok "RNF02: el operario no ve el cliente" || mal "se ve el cliente"
s=$(curl -s -b "$J" "$BASE/api/seguimiento/PED-2026-0101"); echo "$s" | grep -q '"etapa":"ACTUAL"' && ok "Seguimiento con línea de tiempo ($(echo "$s" | grep -o '"etapa"' | wc -l) etapas)" || mal "seguimiento: $s"
p=$(curl -s -b "$J" "$BASE/api/procedimientos"); echo "$p" | grep -q 'PRO-COS-001' && ok "Procedimientos con fuente y versión" || mal "procedimientos"

T=$(curl -s -b "$J" "$BASE/app" | grep -o 'name="_csrf" content="[^"]*"' | sed 's/.*content="//;s/"//')
a=$(curl -s -b "$J" -H "X-CSRF-TOKEN: $T" -H 'Content-Type: application/json' -d '{"pregunta":"como calibro la remalladora"}' "$BASE/api/asistente")
echo "$a" | grep -q 'PRO-COS-001' && ok "Asistente responde con procedimiento oficial (RF01/RF04)" || mal "asistente: $a"
a=$(curl -s -b "$J" -H "X-CSRF-TOKEN: $T" -H 'Content-Type: application/json' -d '{"pregunta":"cual es el menu del comedor"}' "$BASE/api/asistente")
echo "$a" | grep -q 'SIN_INFORMACION' && ok "Asistente sin sustento deriva al responsable (RN02/RF05)" || mal "asistente: $a"
i=$(curl -s -b "$J" -H "X-CSRF-TOKEN: $T" -H 'Content-Type: application/json' -d '{"idTipo":2,"codigoPedido":"PED-2026-0101","descripcion":"Prueba integración: tono fuera de estándar"}' "$BASE/api/incidencias")
echo "$i" | grep -q 'responsable' && ok "Incidencia registrada y derivada: $(echo "$i" | grep -o '"responsable":"[^"]*"')" || mal "incidencia: $i"
i=$(curl -s -o /dev/null -w '%{http_code}' -b "$J" -H "X-CSRF-TOKEN: $T" -H 'Content-Type: application/json' -d '{"idTipo":2,"descripcion":"Prueba de pedido inexistente","codigoPedido":"PED-9999-9999"}' "$BASE/api/incidencias")
[[ "$i" == 400 ]] && ok "Pedido inexistente rechazado por la BD (400)" || mal "código $i"
i=$(curl -s -o /dev/null -w '%{http_code}' -b "$J" -H 'Content-Type: application/json' -d '{"idTipo":2,"descripcion":"sin token csrf en la peticion"}' "$BASE/api/incidencias")
[[ "$i" == 403 ]] && ok "POST sin token CSRF rechazado (403)" || mal "código $i"

echo "I03 Cerrar sesión"
T2=$(curl -s -b "$J" "$BASE/app" | grep -o 'name="_csrf" value="[^"]*"' | head -1 | sed 's/.*value="//;s/"//')
r=$(curl -s -o /dev/null -w '%{redirect_url}' -b "$J" -c "$J" -X POST --data-urlencode "_csrf=$T2" "$BASE/logout")
[[ "$r" == *"/login?logout" ]] && ok "logout redirige a /login?logout" || mal "logout: $r"
c=$(curl -s -o /dev/null -w '%{http_code}' -b "$J" "$BASE/api/ordenes"); [[ "$c" == 401 ]] && ok "tras salir la API responde 401" || mal "código $c"

echo "I04 Login con usuario y contraseña"
rm -f "$J"; r=$(login PASSWORD rtasayco 'Tdv#2026'); [[ "$r" == */app ]] && ok "rtasayco ingresa" || mal "rtasayco: $r"
o=$(curl -s -b "$J" "$BASE/api/ordenes"); echo "$o" | grep -q '"cliente":"Cliente' && ok "SUPERVISOR sí ve el cliente" || mal "supervisor: $o"
rm -f "$J"; r=$(login PASSWORD rtasayco 'mala'); [[ "$r" == *error* ]] && ok "contraseña incorrecta rechazada" || mal "$r"

echo "I05 Fotocheck inexistente y bloqueo por intentos"
rm -f "$J"; r=$(login FOTOCHECK TDV-999999 "" CAMARA); [[ "$r" == *error* ]] && ok "fotocheck inexistente rechazado" || mal "$r"
for n in 1 2 3 4 5; do rm -f "$J"; login PASSWORD lcahua "incorrecta$n" >/dev/null; done
rm -f "$J"; login PASSWORD lcahua 'Tdv#2026' >/dev/null
curl -s -b "$J" "$BASE/login?error" | grep -q 'Demasiados intentos' && ok "tras 5 fallos, lcahua queda bloqueado 15 min aunque use la clave correcta" || mal "sin bloqueo"

echo "I05b Trabajador sin correo ni usuario entra solo con su fotocheck"
rm -f "$J"; r=$(login FOTOCHECK tdv-000104 "" CAMARA); [[ "$r" == */app ]] && ok "TDV-000104 (Pedro Mendoza, sin correo) ingresa por cámara" || mal "$r"
curl -s -b "$J" "$BASE/api/resumen" | grep -q "Pedro Mendoza" && ok "sus módulos responden" || mal "resumen sin datos"

echo "I06 Auditoría en MySQL"
$MYSQL_ROOT asistente_textil -t -e "SELECT id_acceso, codigo_leido, metodo, resultado, LEFT(IFNULL(motivo,''),40) motivo, ip FROM acceso_app WHERE ip IS NOT NULL ORDER BY id_acceso DESC LIMIT 14;" 2>/dev/null
n=$($MYSQL_ROOT -N asistente_textil -e "SELECT COUNT(*) FROM auditoria WHERE tabla='acceso_app' AND origen='SPRING_BOOT'" 2>/dev/null)
[[ "$n" -gt 0 ]] && ok "$n accesos auditados con origen SPRING_BOOT" || mal "sin auditoría"
v=$($MYSQL_ROOT -N asistente_textil -e "CALL sp_verificar_auditoria()" 2>/dev/null); echo "$v" | grep -q INTEGRA && ok "cadena SHA-256 de auditoría: $v" || mal "cadena: $v"
d=$(mysql -h127.0.0.1 -P${DB_PORT:-3306} -usvc_springboot -p'Svc#Spring2026' asistente_textil -e "SELECT * FROM usuario_app" 2>&1)
echo "$d" | grep -q "denied" && ok "svc_springboot no puede leer tablas directamente (mínimo privilegio)" || mal "svc_springboot ve tablas"

rm -f "$J"
echo "== Resultado: $OK correctas, $FALLA fallidas =="
[[ $FALLA -eq 0 ]]
