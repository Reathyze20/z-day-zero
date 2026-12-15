# ADR 0004: Generování interiérů a role Blenderu

- **Stav:** přijato
- **Datum:** 2026-12-15

## Kontext

Do každé budovy musí jít vstoupit a každá má patra a pokoje. Půdorysy jsou
skutečné, tedy nepravoúhlé a různě velké, a mapa je nová pro každý seed. Jeden
předem vyrobený `.glb` na budovu (jako dnešní `panelak.py`) proto nestačí.

## Rozhodnutí

- **Godot generuje stěny, podlahy a pokoje za běhu přímo z polygonu** budovy
  (vytažení hran, dělení půdorysu na pokoje, např. BSP). Logika je v `static func`
  kvůli testům a závisí na seedu.
- **Blender (generátory v Pythonu) dodává sady detailů:** okna, dveře, schody,
  nábytek, střechy. Dnešní `panelak.py` zůstává jako dočasný exteriér a časem se
  převede na díly.
- **Všechny budovy mají obecnou šablonu interiéru** (podle plochy: malá stavba =
  jedna místnost, velká = chodba nebo hala s místnostmi). Typové šablony (panelák,
  rodinný dům, obchod / trafika, hospoda) ji přepisují.
- **Ruční šablona má přednost před generátorem** pro konkrétní budovu nebo typ.
  Skládá se v Godot editoru z dílů z Blenderu.
- **Interiér vzniká jen v okolí hráče** a mimo něj se zahazuje. Cíl je 60 FPS
  na středním počítači. Rozpočet < 5 000 trojúhelníků v `art-style.md` platí pro
  exteriér budovy, interiér se počítá zvlášť.
- **Pohled do interiéru:** zdi mezi kamerou a hráčem se proříznou ditheringovým
  shaderem a patra nad hráčem se skryjí.
- **Složité nebo malé půdorysy se zjednoduší** (zarovnání na pravé úhly).

## Důsledky

- Nový milník 0.0.5 „Interiéry“.
- Loot a zombie potřebují tabulku podle typu budovy s obecnou výchozí.
- Sada detailů je prvním skutečným použitím Blender pipeline mimo panelák.
