# Imagens nas notas: plano

**Desenho:** [2026-12-28-imagens-nas-notas-design.md](../specs/2026-12-28-imagens-nas-notas-design.md)
**Execução:** direta, numa sessão. Testes num executável à parte, com `CFFIXED_USER_HOME` temporário e área de
transferência própria.

- [x] **1. Guardar.** `NoteStore`: grava `<id>.rtfd`, lê o `.rtf` antigo, apaga o antigo só depois de gravar.
      Verificar: ida e volta idêntica; migração; falha de gravação mantém o `.rtf`; trocar imagem por outra de mesmo nome.
- [x] **2. Colocar e ver.** Novo `Images.swift` (criar anexo, célula que encolhe) e `NoteTextView` (colar, soltar).
      Verificar: arquivo, PNG, TIFF, texto com imagem, item "Colar" habilitado, largura ao redimensionar.
- [x] **3. Pegar de volta.** Menu de contexto: "Copiar imagem" e "Salvar imagem…".
      Verificar: bytes idênticos; nome limpo.
- [x] **4. Abrir e salvar em arquivo.** `.rtfd` no abrir/arrastar/"Salvar como…"; aviso ao salvar sem imagens.
      Verificar: `.txt` sem símbolo solto; fechar a aba ainda pede confirmação se as imagens ficaram de fora.
- [x] **5. README** e conferência no app de verdade.

## Onde é mais fácil perder uma imagem

1. Recortar e colar (ou arrastar) um trecho com imagem dentro do Bloquinho: a imagem tem que ir junto.
2. Apagar a imagem, esperar o salvamento automático e desfazer: tem que voltar inteira.
3. Salvar em `.txt` e fechar a aba: tem que pedir confirmação.
4. Pôr marcador ou negrito numa linha que tem imagem: ela continua lá.
5. Duas imagens com o mesmo nome, ou nome com acento: as duas voltam certas.
