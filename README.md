# Simulacija energetskog sustava stambene zgrade s fotonaponskim panelima i baterijskim spremnikom

Simulacijski model energetskog sustava višestambene zgrade, izrađen u sklopu
diplomskog rada na Fakultetu strojarstva i brodogradnje Sveučilišta u Zagrebu.

- **Student:** Oliver Grljević
- **Mentor:** izv. prof. dr. sc. Mihael Cipek
- **Godina:** 2026.

Model obuhvaća fotonaponske panele, baterijski spremnik i razmjenu energije s
elektroenergetskom mrežom po dvotarifnom modelu cijene, a na satnoj razini
računa energetsku bilancu i financijske pokazatelje investicije kroz
tridesetogodišnji period analize.

## Što model sadrži

| Podmodel | Opis |
|---|---|
| Sunčevo zračenje | satni niz iradijancije u ravnini panela iz baze PVGIS, uz provjeru cjelovitosti i fizikalnih granica |
| Fotonaponski sustav | Faimanov toplinski model, empirijski model relativne učinkovitosti, razdvojeni gubici od starenja, zaprljanja, ograničenja izlazne snage i pretvorbe |
| Inverter | model gubitaka s tri člana, uz egzaktno razdvajanje odbačene snage od gubitka pretvorbe |
| Potrošnja zgrade | gradi se na razini pojedinog stana, iz četiri arhetipa dnevnog profila, slučajnog pomaka faze i razlika u godišnjoj potrošnji |
| Cijena energije | dvotarifni sustav s točnim prijelazom na ljetno računanje vremena i hrvatskim praznicima, uključujući pomične |
| Upravljački sustav | pravilo temeljeno na ekonomskoj usporedbi vrijednosti pohrane i prodaje, bez unaprijed zadanih cjenovnih pragova |
| Baterijski spremnik | model ekvivalentnoga strujnog kruga ($R_\mathrm{int}$) u kojemu se učinkovitost izvodi iz unutarnjeg otpora, s toplinskim modelom, aditivnom degradacijom i zaštitnim ograničenjima |
| Financijska analiza | neto sadašnja vrijednost, interna stopa povrata, period povrata, svedeni trošak energije, marginalna vrijednost i granična cijena spremnika |

## Preduvjeti

MATLAB R2025b ili noviji. Model koristi samo osnovnu instalaciju i ne traži
nijedan dodatni paket.

## Pokretanje

1. U datoteci `korisnicko_sucelje.m` postave se parametri zgrade,
   fotonaponskog sustava, spremnika, upravljanja i financijske analize.
2. U radnom direktoriju mora se nalaziti datoteka s meteorološkim podacima
   preuzeta iz baze [PVGIS](https://re.jrc.ec.europa.eu/pvg_tools/), u obliku
   u kojem je ta baza isporučuje. Program je pronalazi sam, po uzorku
   `Timeseries_*.csv`. Priložena datoteka za Zagreb (2005.–2023.) služi kao
   primjer; niz može biti proizvoljne duljine, a model ga po potrebi ciklički
   produžuje ili skraćuje na zadani period analize.
3. Pokrene se skript `GLAVNI_PROGRAM.m`.

Program ispisuje tekstualni izvještaj i crta grafičke prikaze. Slike se
zadano spremaju u mapu `../slike/`, dakle izvan ovog direktorija; ako ta mapa
ne postoji, treba je stvoriti ili promijeniti `opcije.mapa_slika`.

Simulacija referentne konfiguracije kroz 262 968 vremenskih koraka traje
približno 25 sekundi, a cjelovita analiza osjetljivosti približno osam minuta,
na uobičajenom osobnom računalu.

## Moduli

| Datoteka | Uloga |
|---|---|
| `GLAVNI_PROGRAM.m` | glavni skript: učitavanje parametara, pokretanje simulacije i prikaza |
| `korisnicko_sucelje.m` | svi korisnički parametri simulacije |
| `priprema_meteo_podataka.m` | učitavanje i provjera podataka PVGIS |
| `prosiri_meteo.m` | ciklički nastavak ili skraćivanje niza |
| `pokreni_simulaciju.m` | povezivanje modela u lanac |
| `model_pv_panela.m` | model fotonaponskog sustava |
| `model_potrosaca_nko.m` | model potrošnje zgrade |
| `cijena_elektricne_energije.m` | dvotarifni model cijene |
| `ems.m` | energetski upravljački sustav |
| `model_baterije.m` | model baterijskog spremnika |
| `fin_i_inv_analiza.m` | financijska i investicijska analiza |
| `ispis_i_prikaz.m` | izvještaj i grafički prikazi rezultata |
| `analiza_osjetljivosti.m` | analiza osjetljivosti i Monte Carlo simulacije |
| `crtaj_osjetljivost.m` | grafički prikazi analize osjetljivosti |
| `crtaj_modele.m` | grafički prikazi karakteristika modela |
| `validacija_pvgis.m` | usporedba modela s proračunom baze PVGIS |

## Referentna konfiguracija i rezultati

Zgrada s 20 stanova u Zagrebu, 90 kWp fotonaponskih panela i 20 kWh
baterijskog spremnika, uz devetnaestogodišnji niz satnih podataka proširen na
tridesetogodišnji period analize:

| Pokazatelj | Vrijednost |
|---|---|
| Specifični prinos | 1219 kWh/kWp godišnje |
| Omjer iskorištenosti (PR) | 0,782 |
| Neto sadašnja vrijednost (samo paneli) | 125 811 EUR |
| Interna stopa povrata (samo paneli) | 15,1 % |
| Diskontirani period povrata | 9,0 godina |
| Marginalna vrijednost spremnika | −8251 EUR |
| Granična cijena spremnika | 211 EUR/kWh |
| Samodostatnost | 38,7 % → 43,3 % sa spremnikom |

Model fotonaponskog sustava provjeren je usporedbom s vlastitim proračunom
baze PVGIS, s kojim se godišnji prinos podudara unutar 0,7 %.

## Napomena

Kod je objavljen uz diplomski rad radi uvida u provedbu modela. Tarifni i
regulatorni podaci odnose se na stanje u vrijeme izrade rada, pa ih pri svakoj
praktičnoj primjeni treba provjeriti.
