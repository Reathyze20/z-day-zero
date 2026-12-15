# ADR 0002: Grafika vlastní, generativní AI jen na placeholdery

- **Stav:** navrženo (potvrdit do 0.1.0)
- **Datum:** 2026-12-15

## Kontext

Steam vyžaduje označit AI obsah, který hráč vidí nebo slyší. Úspěšné tituly
takové označení mají výrazně méně často než ty neúspěšné a AI vzhled hře
nepomáhá odlišit se. Zároveň je low-poly styl naučitelný a velkou část
(budovy, ploty, regály) jde generovat kódem.

## Rozhodnutí

- Finální modely: vlastní generátory (Python v Blenderu) + ruční modelování.
- AI na kód, nástroje a návrhy: ano.
- Generativní 3D/2D (Tripo apod.): jen dočasné placeholdery v greyboxu,
  označené prefixem `tmp_` a nahrazené před vydáním čehokoli veřejného.

## Důsledky

- Pomalejší výroba grafiky, ale jednotný a vlastní vzhled.
- Před Steam stránkou zkontrolovat, že ve hře nezůstal žádný `tmp_` asset.
