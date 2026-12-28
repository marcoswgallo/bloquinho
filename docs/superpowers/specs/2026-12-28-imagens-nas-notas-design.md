# Imagens nas notas

**Status:** aprovado e implementado em 2026-12-28

## Para quê

Guardar uma imagem dentro de uma nota e poder pegá-la de volta depois, se precisar.

- **Objetivo:** a imagem entra fácil, fica salva sozinha e sai igual entrou.
- **Fora do escopo:** redimensionar à mão, cortar, desenhar em cima, legendas, galeria.
- **Seria um fracasso se:** uma imagem ou uma nota antiga se perdesse, ou a imagem voltasse com qualidade pior.

## Caminhos considerados

1. **Imagem dentro da nota, em `.rtfd` (escolhido).** Formato nativo do macOS: um pacote com o texto e os arquivos
   das imagens. Apagar a nota apaga as imagens junto. Em troca, fora do mundo Apple o pacote não abre bem.
2. **Pasta de imagens separada, com a nota apontando para ela.** Mantém o `.rtf`, mas exige uma marcação própria, e a
   imagem some da nota se o arquivo for movido ou apagado.

Testado em 2026-12-28: o `.rtf` descarta as imagens; o `.rtfd` devolve o arquivo idêntico, inclusive com duas imagens de
mesmo nome e depois de regravar.

## Como funciona

**Colocar**
- ⌘V (e o "Colar" do menu de contexto): imagem copiada ou arquivo de imagem copiado no Finder entra no cursor.
- Se a área de transferência tiver texto e imagem, entra o texto limpo, como hoje. Arquivo de imagem é exceção: entra a imagem.
- Arrastar um arquivo de imagem para a nota insere onde soltar. Soltar `.txt`/`.rtf` continua abrindo numa aba.
- Arquivo de imagem entra sem alteração, com o nome original. Imagem copiada que não vier em PNG é guardada em PNG.

**Ver**
- Imagem mais larga que o texto aparece reduzida até caber e acompanha a largura da janela. O arquivo guardado não muda.

**Pegar de volta**
- Botão direito na imagem: "Salvar imagem…" (o arquivo original) e "Copiar imagem".

**Guardar**
- As notas passam a ser `notes/<id>.rtfd`. Ao carregar, se não houver `.rtfd`, lê o `.rtf` antigo.
- O `.rtf` antigo só é apagado depois que o `.rtfd` for gravado com sucesso.
- Apagar a nota apaga os dois.

**Abrir e salvar em arquivo**
- "Abrir…" e arrastar passam a aceitar `.rtfd`. "Salvar como…" ganha "RTFD (com imagens)", já escolhido se a nota tiver imagem.
- Salvar nota com imagem em `.rtf` ou `.txt` avisa antes que as imagens não vão junto, também no ⌘S.

**Ajustes ao redor**
- O filtro de formatação preserva imagens e segue limpando o resto.
- A imagem não conta como caractere nem vira título da aba, e não deixa um símbolo solto no `.txt`.
- Atualizar o README.

## Restrições

- macOS 14 ou mais novo, só AppKit, sem dependências novas.
- Testar numa cópia do app com `CFFIXED_USER_HOME` apontando para uma pasta temporária, sem tocar nas notas reais nem na
  área de transferência.
- Fazer backup das notas reais antes da primeira instalação. Reinstalar o app e publicar versão, só com o ok do dono.

## A critério de quem implementa

Organização do código, nomes das imagens coladas e textos exatos dos avisos.
