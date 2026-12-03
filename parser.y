%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int yylex(void);
void yyerror(const char *mensaje);
extern FILE *yyin;

/* ambito = -1: global; otro valor: indice de la funcion propietaria.
   Una firma conserva los tipos en orden: "ii" significa (int, int). */
static struct {
    char nombre[64], firma[33];
    int ambito, tipo, funcion, constante;
} tabla[128];
static int n, actual = -1, errores_semanticos = 0, numero;
static int errores_sintacticos = 0;
extern int errores_lexicos;

static void error(int linea, const char *nombre, const char *mensaje)
{
    fprintf(stderr, "Renglon %d: %s: %s.\n", linea, nombre, mensaje);
    ++errores_semanticos;
}

%}


%locations
%define parse.error detailed

%code requires {
    typedef struct {
        int tipo;
        int categoria;
    } Expresion;

    #define CAT_INVALIDA   0
    #define CAT_LVALUE     1
    #define CAT_RVALUE     2
    #define CAT_CONSTANTE  3
}

%union {
    char nombre[64];
    char lista[33];
    int tipo;
    Expresion expr;
}

%token CABECERA DEFINE CONST INT DOUBLE RETURN MAIN PRINTF TEXTO ENTERO DECIMAL INVALIDO
%nonassoc IF
%nonassoc ELSE
%token WHILE


%token OP_MUL OP_DIV OP_MOD OP_ADD OP_SUB OP_SHL OP_SHR OP_LE OP_LEQ OP_GE OP_GEQ OP_EQ OP_NEQ OP_BW_AND OP_BW_XOR OP_BW_OR OP_AND OP_OR OP_ASSIGN
%token INVALID
%token SEMICOLON COMMA
%token L_PAREN R_PAREN L_BRACKET R_BRACKET
%token <nombre> ID
%type <tipo> tipo
%type <expr> literal expresion
%type <lista> argumentos argumentos_opt
%right OP_ASSIGN
%left OP_OR
%left OP_AND
%left OP_BW_OR
%left OP_BW_XOR
%left OP_BW_AND
%left OP_EQ OP_NEQ
%left OP_LE OP_LEQ OP_GE OP_GEQ
%left OP_SHL OP_SHR
%left OP_ADD OP_SUB
%left OP_MUL OP_DIV OP_MOD


%{
static int declarar(const char *, int, int, int, int);
static int resolver(const char *, int, int);
static int llamar(const char *, const char *, int);
static void agregar(char *, int);
static void retorno(int, int);
static Expresion operar(Expresion, int, Expresion, int);
%}

%%

programa:
      inc_def_consts funciones inicio_main cuerpo
    | INVALID error {
        fprintf(stderr, "Renglon %d: Token invalido\n", @1.first_line);
        yyerrok;
      }
    ;

inc_def_consts:

    | inc_def_consts CABECERA
    | inc_def_consts definicion
    | inc_def_consts constante
    ;

definicion:
      DEFINE ID literal
        { declarar($2, $3.tipo, 0, 1, @2.first_line); }
    | DEFINE error
        {
          fprintf(stderr, "Renglon %d: Definicion invalida\n", @1.first_line);
          ++errores_semanticos;
        }
    ;

inicio_main:
      INT MAIN L_PAREN R_PAREN
        { actual = declarar("main", INT, 1, 0, @2.first_line); }
    ;

constante:
    CONST tipo ID OP_ASSIGN literal SEMICOLON
        { declarar($3, $2, 0, 1, @3.first_line); }
    ;

funciones:
      /* vacio */
    | funciones funcion
    | funciones error {yyerrok;}
    ;

funcion:
      cabecera L_PAREN parametros_opt R_PAREN cuerpo
        { actual = -1; }
    ;

cabecera:
      tipo ID
        { actual = declarar($2, $1, 1, 0, @2.first_line); }
    ;

parametros_opt:
      /* vacio */
    | parametros
    ;

parametros:
      parametro
    | parametros COMMA parametro
    ;

parametro:
      tipo ID
        {
            declarar($2, $1, 0, 0, @2.first_line);
            agregar(tabla[actual].firma, $1);
        }
    ;

variable:
      tipo ID
        { declarar($2, $1, 0, 0, @2.first_line); }
    ;

tipo:
      INT
        { $$ = INT; }
    | DOUBLE
        { $$ = DOUBLE; }
    ;

cuerpo:
      L_BRACKET sentencias RETURN expresion SEMICOLON R_BRACKET
        { retorno($4.tipo, @3.first_line); }
    ;

bloque_o_sent:
       bloque
     | sentencia
     ;

bloque:
     L_BRACKET sentencias R_BRACKET
     ;


if:
     IF L_PAREN expresion R_PAREN bloque_o_sent %prec IF|
     IF L_PAREN expresion R_PAREN bloque_o_sent ELSE bloque_o_sent
     ;

while:
     WHILE L_PAREN expresion R_PAREN bloque_o_sent
     ;

sentencias:
      /* vacio */
    | sentencias sentencia
    ;

sentencia:
      variable SEMICOLON
    | variable OP_ASSIGN expresion SEMICOLON
    | expresion SEMICOLON
    | PRINTF L_PAREN TEXTO mas_argumentos R_PAREN SEMICOLON
    | error SEMICOLON
    | if
    | while
    ;

argumentos_opt:
      /* vacio */
        { $$[0] = 0; }
    | argumentos
        { strcpy($$, $1); }
    ;

argumentos:
      expresion
        { $$[0] = 0; agregar($$, $1.tipo); }
    | argumentos COMMA expresion
        { strcpy($$, $1); agregar($$, $3.tipo); }
    ;

mas_argumentos:
      /* vacio */
    | mas_argumentos COMMA expresion
    ;

literal:
      ENTERO
        { $$.tipo = INT; $$.categoria = CAT_CONSTANTE; }
    | DECIMAL
        { $$.tipo = DOUBLE; $$.categoria = CAT_CONSTANTE; }
    ;

expresion:
      literal
        { $$ = $1; }
    | ID
        {
            int i = resolver($1, 0, @1.first_line);

            if (i < 0) {
                $$.tipo = 0;
                $$.categoria = CAT_INVALIDA;
            }
            else {
                $$.tipo = tabla[i].tipo;

                if (tabla[i].constante)
                    $$.categoria = CAT_CONSTANTE;
                else
                    $$.categoria = CAT_LVALUE;
            }
        }
    | ID L_PAREN error R_PAREN
        { yyerrok; }
    | ID L_PAREN argumentos_opt R_PAREN
        {
            $$.tipo = llamar($1, $3, @1.first_line);
            $$.categoria = CAT_RVALUE;
        }
    | L_PAREN expresion R_PAREN
        { $$ = $2; }
    | expresion OP_MUL expresion
        { $$ = operar($1, OP_MUL, $3, @2.first_line); }
    | expresion OP_DIV expresion
        { $$ = operar($1, OP_DIV, $3, @2.first_line); }
    | expresion OP_MOD expresion
        { $$ = operar($1, OP_MOD, $3, @2.first_line); }
    | expresion OP_ADD expresion
        { $$ = operar($1, OP_ADD, $3, @2.first_line); }
    | expresion OP_SUB expresion
        { $$ = operar($1, OP_SUB, $3, @2.first_line); }
    | expresion OP_SHL expresion
        { $$ = operar($1, OP_SHL, $3, @2.first_line); }
    | expresion OP_SHR expresion
        { $$ = operar($1, OP_SHR, $3, @2.first_line); }
    | expresion OP_LE expresion
        { $$ = operar($1, OP_LE, $3, @2.first_line); }
    | expresion OP_LEQ expresion
        { $$ = operar($1, OP_LEQ, $3, @2.first_line); }
    | expresion OP_GE expresion
        { $$ = operar($1, OP_GE, $3, @2.first_line); }
    | expresion OP_GEQ expresion
        { $$ = operar($1, OP_GEQ, $3, @2.first_line); }
    | expresion OP_EQ expresion
        { $$ = operar($1, OP_EQ, $3, @2.first_line); }
    | expresion OP_NEQ expresion
        { $$ = operar($1, OP_NEQ, $3, @2.first_line); }
    | expresion OP_ASSIGN expresion
        { $$ = operar($1, OP_ASSIGN, $3, @2.first_line); }
    ;

%%

static int declarar(const char *nombre, int tipo, int funcion, int constante, int linea)
{
    for (int i = 0; i < n; ++i)
        if (tabla[i].ambito == actual && !strcmp(tabla[i].nombre, nombre)) {
            error(linea, nombre, "declaracion duplicada");
            if (!funcion) return i;
            /* Analizar el cuerpo duplicado sin alterar la primera firma. */
            nombre = "<funcion duplicada>";
            break;
        }
    if (n == 128) { fputs("Tabla llena.\n", stderr); exit(2); }
    strcpy(tabla[n].nombre, nombre);
    tabla[n].tipo = tipo;
    tabla[n].funcion = funcion;
    tabla[n].ambito = actual;
    tabla[n].constante = constante;
    tabla[n].firma[0] = '\0';
    return n++;
}

static int resolver(const char *nombre, int funcion, int linea)
{
    for (int i = n - 1; i >= 0; --i)
        if ((tabla[i].ambito == actual || tabla[i].ambito == -1)
            && !strcmp(tabla[i].nombre, nombre)) {
            if (tabla[i].funcion == funcion) return i;
            error(linea, nombre, "uso incorrecto como dato o funcion");
            return -1;
        }
    error(linea, nombre, "sin declaracion visible en este ambito");
    return -1;
}

static void agregar(char *lista, int tipo)
{
    size_t pos = strlen(lista);
    if (pos == 32) { fputs("Maximo: 32 parametros o argumentos.\n", stderr); exit(2); }
    lista[pos] = tipo == INT ? 'i' : tipo == DOUBLE ? 'd' : '?';
    lista[pos + 1] = 0;
}

/* Regla de aula: se admite int -> double, pero no double -> int implicito. */
static int llamar(const char *nombre, const char *args, int linea)
{
    int i = resolver(nombre, 1, linea);
    if (i < 0) return 0;
    const char *firma = tabla[i].firma;
    if (strlen(firma) != strlen(args)) {
        fprintf(stderr, "Renglon %d: %s espera %zu argumentos; recibio %zu.\n",
                linea, nombre, strlen(firma), strlen(args));
        ++errores_semanticos;
        return 0;
    }
    for (int k = 0; args[k]; ++k)
        if (args[k] == 'd' && firma[k] == 'i') {
            fprintf(stderr, "Renglon %d: %s, argumento %d: se esperaba int; se recibio double.\n",
                    linea, nombre, k + 1);
            ++errores_semanticos;
            return 0;
        }
    return tabla[i].tipo;
}

static void retorno(int tipo, int linea)
{
    if (tabla[actual].tipo == INT && tipo == DOUBLE)
        error(linea, tabla[actual].nombre, "return double en una funcion int");
}

/* Cero significa tipo invalido: evita repetir un error de un operando. */
static Expresion operar(Expresion a, int op, Expresion b, int linea)
{
    Expresion r = {0, CAT_INVALIDA};

    if (!a.tipo || !b.tipo)
        return r;

    if (op == OP_ASSIGN) {

        if (a.categoria != CAT_LVALUE) {
            error(linea, "asignacion",
                  "el operando izquierdo no es asignable");
            return r;
        }

        if (a.tipo == INT && b.tipo == DOUBLE) {
            error(linea, "asignacion",
                  "no se permite conversion implicita de double a int");
            return r;
        }

        r.tipo = a.tipo;
        r.categoria = CAT_RVALUE;
    }
    else if (op == OP_MOD && (a.tipo != INT || b.tipo != INT)) {

        error(linea, "%", "requiere dos enteros");

    }
    else {
        r.tipo = (a.tipo == DOUBLE || b.tipo == DOUBLE)
                     ? DOUBLE : INT;

        r.categoria = CAT_RVALUE;
    }

    //printf("E%d | renglon %d | %d | %s\n",
           //++numero, linea, op,
           //r.tipo == INT ? "int" :
           //r.tipo == DOUBLE ? "double" : "invalido");

    return r;
}

void yyerror(const char *mensaje)
{
    ++errores_sintacticos;
    (void)mensaje;
    fprintf(stderr, "Renglon %d: error sintactico.\n", yylloc.first_line);
		fprintf(stderr, "%s", mensaje);
}


static const char *nombre_tipo(int tipo)
{
    switch (tipo) {
        case INT:    return "int";
        case DOUBLE: return "double";
        default:     return "invalido";
    }
}

static const char *nombre_clase(int i)
{
    if (tabla[i].funcion)
        return "Funcion";

    if (tabla[i].constante)
        return "Constante";

    return "Variable";
}

static void imprimir_tabla(void)
{
    printf("\n");
    printf("===============================================================\n");
    printf("                    TABLA DE SIMBOLOS\n");
    printf("===============================================================\n");

    printf("%-18s %-12s %-10s %-18s %-15s\n",
           "Nombre", "Clase", "Tipo", "Ambito",
           "Aridad/Constante");

    printf("---------------------------------------------------------------\n");

    for (int i = 0; i < n; ++i) {

        char ambito[64];
        char atributo[16];

        if (tabla[i].ambito == -1)
            strcpy(ambito, "Global");
        else
            snprintf(ambito, sizeof(ambito), "%s",
                     tabla[tabla[i].ambito].nombre);

        if (tabla[i].funcion) {
            snprintf(atributo, sizeof(atributo), "%zu",
                     strlen(tabla[i].firma));
        }
        else if (tabla[i].constante) {
            strcpy(atributo, "Si");
        }
        else {
            strcpy(atributo, "No");
        }

        printf("%-18s %-12s %-10s %-18s %-15s\n",
               tabla[i].nombre,
               nombre_clase(i),
               nombre_tipo(tabla[i].tipo),
               ambito,
               atributo);
    }

    printf("===============================================================\n");
}


static void imprimir_resumen(void)
{
    int total = errores_lexicos
              + errores_sintacticos
              + errores_semanticos;

    printf("\n");
    printf("================================================\n");
    printf("                 RESUMEN FINAL\n");
    printf("================================================\n");

    printf("Errores lexicos:     %d\n", errores_lexicos);
    printf("Errores sintacticos: %d\n", errores_sintacticos);
    printf("Errores semanticos:  %d\n", errores_semanticos);

    printf("-----------------------------------------------\n");
    printf("Total de errores:    %d\n", total);

    printf("Estado del analisis: %s\n",
           total == 0 ? "Correcto" : "Con errores");

    printf("================================================\n");
}


int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "Uso: %s prueba.c\n", argv[0]);
        return 1;
    }

    yyin = fopen(argv[1], "r");

    if (!yyin) {
        perror(argv[1]);
        return 1;
    }

    int fallo = yyparse();

    fclose(yyin);

    imprimir_tabla();
    imprimir_resumen();

    return fallo || errores_lexicos ||
           errores_sintacticos || errores_semanticos;
}
