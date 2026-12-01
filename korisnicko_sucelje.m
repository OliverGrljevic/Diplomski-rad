function [PV, ZGRADA, BAT, INV, EMS] = korisnicko_sucelje()
% KORISNICKO_SUCELJE - Svi korisnicki parametri simulacije na jednom mjestu
%
% Korisnik mijenja samo ovu datoteku - ostatak simulacije ostaje nepromijenjen.
%
% Izlazi:
%   PV     : parametri fotonaponskog sustava
%   ZGRADA : parametri zgrade i potrosnje
%   BAT    : parametri baterijskog sustava
%   INV    : parametri investicije i financijske projekcije
%   EMS    : parametri energetskog upravljackog sustava
%
% Sve vrijednosti konfigurirane su prema referentnoj konfiguraciji
% (zgrada s 20 stanova u Zagrebu, 90 kWp PV, 20 kWh LiFePO4 baterija).


% ================================================================
%% PV SUSTAV
% ================================================================
PV.povrsina_m2  = 400;      % [m2]      povrsina PV panela (krov zgrade)
PV.eff_stc      = 0.225;    % [-]       ucinkovitost pri STC (monokristalni Si)
PV.deg_godisnje = 0.005;    % [-/god]   godisnje starenje panela (0,5 %/god)
PV.dc_ac_ratio  = 1.20;     % [-]       omjer DC/AC (naddimenzioniranje polja)
PV.eta_inv_max  = 0.975;    % [-]       maksimalna ucinkovitost invertera

% ================================================================
%% ZGRADA
% ================================================================
ZGRADA.broj_katova      = 10;      % [-]         broj katova
ZGRADA.stanova_po_katu  = 2;       % [-]         stanova po katu
ZGRADA.kWh_stan_god     = 3500;    % [kWh/god]   prosj. godisnja potrosnja po stanu (HR prosjek)
ZGRADA.P_vrs_stan_kW    = 6.0;     % [kW/stan]   vrsna instalirana snaga po stanu
                                   %             (bez el. grijanja ~6, s toplinskom pumpom ~10)

% Heterogenost stanova (varijacije u nacinu zivota)
ZGRADA.sigma_stan       = 0.25;    % [-]  rasprsenje godisnje potrosnje medu stanovima (lognormalno)
ZGRADA.pomak_faze_h     = 2.0;     % [h]  maksimalni pomak dnevnog profila po stanu (+/-)
ZGRADA.sjeme_rng        = 42;      % [-]  fiksno sjeme generatora -> reproducibilnost

% Izvedena vrijednost
ZGRADA.broj_stanova = ZGRADA.broj_katova * ZGRADA.stanova_po_katu;

% ================================================================
%% BATERIJA (LiFePO4)
% ================================================================
% Dimenzioniranje prema broju stanova
BAT.kWh_po_stanu    = 1;                        % [kWh/stan]  osnova za dimenzioniranje kapaciteta
BAT.kW_po_stanu     = 0.5 * BAT.kWh_po_stanu;   % [kW/stan]   osnova za maksimalnu snagu

% Izvedeni parametri (automatski iz broja stanova)
BAT.kapacitet_kWh   = BAT.kWh_po_stanu * ZGRADA.broj_stanova;
BAT.P_max_kW        = BAT.kW_po_stanu  * ZGRADA.broj_stanova;

% Radni parametri
BAT.C_rate_max      = 0.5;     % [1/h]   maksimalni C-rate (LiFePO4 tipicno 0,5C)
BAT.SoC_min         = 0.20;    % [-]     donja granica SoC (BMS)
BAT.SoC_max         = 0.80;    % [-]     gornja granica SoC (BMS)
BAT.SoC_poc         = 0.50;    % [-]     pocetni SoC pri startu simulacije

% --- Elektricni model (Rint): gubici se izvode iz unutarnjeg otpora ---
BAT.V_nom_V         = 51.2;    % [V]     nominalni napon baterijskog niza
BAT.R0_ref_ohm      = 0.005;   % [ohm]   unutarnji otpor pri referentnom kapacitetu
BAT.kap_ref_kWh     = 20.0;    % [kWh]   referentni kapacitet za skaliranje otpora
                               %         R0 = R0_ref * (kap_ref/kapacitet)
                               %         (veci niz -> vise paralelnih modula -> manji otpor)
BAT.eta_konverter   = 0.975;   % [-]     ucinkovitost dvosmjernog pretvaraca (po smjeru)

% Toplinski parametri
BAT.T_okoline       = 20.0;    % [C]     referentna temperatura okoline
BAT.Rth_K_per_kW    = 8.0;     % [K/kW]  toplinska otpornost kucista
BAT.Cth_kWh_K       = 2.5;     % [kWh/K] toplinski kapacitet kucista
BAT.T_max_BMS       = 50.0;    % [C]     BMS gornja temperaturna zastita
BAT.T_min_BMS       = -5.0;    % [C]     BMS donja temperaturna zastita
BAT.T_pun_min       = 0.0;     % [C]     ispod ove temperature BMS zabranjuje punjenje
BAT.T_pun_puna      = 5.0;     % [C]     iznad ove temperature punjenje bez ogranicenja

% Degradacija (aditivno blijedjenje kapaciteta)
BAT.deg_po_ciklusu  = 6.67e-5; % [-]     ciklicki gubitak po ekvivalentnom ciklusu
                               %         (~3000 ciklusa do 80 % SoH)
BAT.k_kalendarska   = 0.0387;  % [1/sqrt(god)] kalendarsko blijedjenje Q = k*sqrt(t)
                               %         (0,0387 -> 15 % gubitka nakon 15 godina)
BAT.SoH_min         = 0.60;    % [-]     SoH na kojem se baterija smatra istrosenom

% Zamjena baterije
BAT.zamjena_bat     = true;    % [-]     modelirati zamjenu baterije po isteku vijeka?
BAT.vijek_max_god   = 20;      % [god]   gornja granica vijeka ako SoH ne padne do SoH_min

BAT.samopraznjenje_h = 3.5e-5; % [1/h]   stopa samopraznjenja pri 25 C

% ================================================================
%% INVESTICIJA I FINANCIJSKA PROJEKCIJA
% ================================================================
INV.cijena_pv_EUR_kWp    = 750;     % [EUR/kWp]  paneli + inverter + konstrukcija
INV.cijena_bat_EUR_kWh   = 500;     % [EUR/kWh]  LiFePO4 sustav (ukljucuje BMS i kabele)
INV.udio_montaze         = 0.10;    % [-]        instalacija, elektro, projektiranje
INV.odrzavanje_pv        = 0.005;   % [-/god]    O&M PV dijela (0,5 %): ciscenje, inspekcija
INV.odrzavanje_bat       = 0.008;   % [-/god]    O&M baterijskog dijela (0,8 %): BMS, servis
INV.inflacija_odrzavanja = 0.020;   % [-/god]    rast troskova odrzavanja
INV.diskontna_stopa      = 0.05;    % [-]        nominalna diskontna stopa: 5 % prema
                                    %            referentnoj stopi HBOR-a za zelene investicije
INV.pad_cijene_bat       = 0.05;    % [-/god]    godisnji pad trzisne cijene baterija
INV.n_god_analiza        = 30;      % [god]      period financijske analize (vijek PV ~25-30 god)

% ================================================================
%% PROJEKCIJA CIJENE ELEKTRICNE ENERGIJE
% ================================================================
% Dvotarifni sustav (Model Bijeli) ostaje osnovni model cijene. Promjena
% razine tarife kroz vrijeme modelira se godisnjim stopama rasta, odvojeno
% za kupovnu i otkupnu cijenu, jer te dvije komponente nisu vezane istim
% regulatornim mehanizmom.
INV.rast_cijene_kupnja   = 0.03;    % [-/god]    godisnji rast kupovne cijene (VT i NT)
INV.rast_cijene_prodaja  = 0.03;    % [-/god]    godisnji rast otkupne cijene (Ci)

% Tarife Model Bijeli (HEP Elektra, od 01.11.2025.) - razina u prvoj godini
INV.VT_kupnja            = 0.158500;  % [EUR/kWh]
INV.NT_kupnja            = 0.084500;  % [EUR/kWh]
INV.CiVT                 = 0.077751;  % [EUR/kWh]
INV.CiNT                 = 0.038150;  % [EUR/kWh]

% ================================================================
%% ENERGETSKI UPRAVLJACKI SUSTAV (EMS)
% ================================================================
% Odluka se donosi ekonomskim testom: pohrana se preferira kada je
% ocekivana vrijednost pohranjenog kWh (izbjegnuta kupnja, korigirana
% ucinkovitoscu ciklusa) veca od trenutne otkupne cijene.

EMS.eta_rt_ocekivani    = 0.92;    % [-]  ocekivana ucinkovitost ciklusa u odluci EMS-a
EMS.auto_pragovi        = true;    % [-]  pragove izracunati iz tarife (true) ili koristiti rucne
EMS.prag_pohrana_EUR    = 0.09;    % [EUR/kWh] rucni prag pohrane (ako je auto_pragovi = false)
EMS.prag_praznjenje_EUR = 0.11;    % [EUR/kWh] rucni prag praznjenja

% Upravljacki udjeli (1,0 = baterija preuzima cijeli visak/manjak)
EMS.udio_pohrana_visak  = 1.00;    % [-]  udio viska koji ide u bateriju
EMS.udio_bat_vrh        = 1.00;    % [-]  udio manjka koji baterija pokriva u skupim satima
EMS.udio_bat_ostalo     = 0.00;    % [-]  udio manjka koji baterija pokriva u jeftinim satima
                                   %      (0 = energija se cuva za skupe sate)

% --- Ogranicenje prikljucne snage (faktor istovremenosti) ---
% f = 0,5 + 0,5/sqrt(N): za N=20 -> f~0,61, za N=40 -> f~0,58, za N=5 -> f~0,72
f_ist = 0.5 + 0.5 / sqrt(ZGRADA.broj_stanova);
EMS.P_prikljucak_max_kW = ceil(ZGRADA.P_vrs_stan_kW * ZGRADA.broj_stanova * f_ist / 5) * 5;
EMS.f_istovremenosti    = f_ist;

% Ogranicenje predaje u mrezu (prikljucna snaga vrijedi u oba smjera)
EMS.P_predaja_max_kW    = EMS.P_prikljucak_max_kW;

end
