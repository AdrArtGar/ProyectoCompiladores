%option noyywrap noinput nounput yylineno
%{
#include <string.h>
#include "parser.h"
#define YY_USER_ACTION yylloc.first_line = yylineno;
int errores_lexicos = 0;
%}
%x IN_COMMENT

ID      [a-zA-Z_][a-zA-Z_0-9]*
D       [0-9]
EXP     [eE][+-]?{D}+
REAL    ({D}+"."{D}*|"."{D}+)({EXP})?|{D}+{EXP}


%%
"#include"[ \t]*"<"[^>]*">"   return CABECERA;
"#define"                     return DEFINE;
"int"                         return INT;
"double"                      return DOUBLE;
"const"                       return CONST;
"return"                      return RETURN;
"main"                        return MAIN;
"printf"                      return PRINTF;
"if"                          return IF;
"else"                        return ELSE;
"while"                       return WHILE;
{REAL}                        return DECIMAL;
"*"                           return OP_MUL;
"/"                           return OP_DIV;
"%"                           return OP_MOD;
"+"                           return OP_ADD;
"-"                           return OP_SUB;
"<<"                          return OP_SHL;
">>"                          return OP_SHR;
"<"                           return OP_LE;
"<="                          return OP_LEQ;
">"                           return OP_GE;
">="                          return OP_GEQ;
"=="                          return OP_EQ;
"!="                          return OP_NEQ;
"&"                           return OP_BW_AND;
"^"                           return OP_BW_XOR;
"|"                           return OP_BW_OR;
"&&"                          return OP_AND;
"||"                          return OP_OR;
"="                           return OP_ASSIGN;
";"                           return SEMICOLON;
"("                           return L_PAREN;
")"                           return R_PAREN;
"{"                           return L_BRACKET;
"}"                           return R_BRACKET;
","                           return COMMA;
{D}+                          return ENTERO;
{ID}                          {
                                  if (yyleng >= sizeof yylval.nombre) return INVALIDO;
                                  strcpy(yylval.nombre, yytext);
                                  return ID;
                              }
\"([^\"\\\n]|\\.)*\"          return TEXTO;
"//"[^\n]*\n                  ;
<INITIAL>{
"/*"                          yybegin(IN_COMMENT);
}
<IN_COMMENT>{
"*/"                          yybegin(INITIAL);
[^*\n]+                       ;
"*"                           ;
\n                            ; //yylineno++;
}
[ \t\r\n]+                    ;
.                             {
                                ++errores_lexicos;
                                return INVALID;
                              }
%%
