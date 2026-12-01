function OS = analiza_osjetljivosti(opcije)
% ANALIZA_OSJETLJIVOSTI - Analiza osjetljivosti i stohastika cijene tarife
%
% Provodi:
%   1. jednoparametarske pomete tehnickih parametara (kapacitet baterije,
%      povrsina PV-a, degradacija panela) - uz ponovno pokretanje simulacije
%   2. jednoparametarske pomete financijskih parametara (diskontna stopa,
%      cijena baterije, rast tarife) - analiticki, iz energetske razlucbe
%   3. tornado dijagram utjecaja pojedinog parametra na NPV
%   4. stohasticku analizu putanje tarife (Monte Carlo) i granicu
%      rentabilnosti sustava
%
% Kljucna metodoloska napomena za tocke 2 i 4:
% odluka EMS-a u automatskom nacinu ovisi samo o ODNOSU cijena unutar dana,
% a ne o njihovoj razini. Ako se sve cetiri tarifne komponente skaliraju
% istim faktorom, raspored punjenja i praznjenja baterije ostaje nepromijenjen.
% Zato se financijski pokazatelji za proizvoljnu putanju tarife mogu
% izracunati egzaktno iz jednom provedene simulacije, razlucivanjem
% energije po tarifnim razredima (VT/NT). Uvjet nepromijenjene odluke
% provjerava se za svaku putanju i odstupanja se prijavljuju.
%
% ULAZI:
%   opcije : (opcionalno) struct
%              .n_mc          : broj Monte Carlo putanja (zadano 2000)
%              .sigma_tarifa  : godisnja volatilnost rasta tarife (zadano 0.08)
%              .rho           : korelacija rasta kupovne i otkupne cijene (0.7)
%              .spremi_slike  : spremi figure u ../slike (zadano true)
%              .mapa_slika    : odredisna mapa
%              .datoteka_mat  : gdje spremiti rezultate (zadano 'osjetljivost.mat')
%
% IZLAZ:
%   OS : struct sa svim rezultatima analize

    if nargin < 1, opcije = struct(); end
    n_mc    = getparam(opcije, 'n_mc',         2000);
    sig_tar = getparam(opcije, 'sigma_tarifa', 0.08);
    rho     = getparam(opcije, 'rho',          0.70);
    spremi  = getparam(opcije, 'spremi_slike', true);
    mapa    = getparam(opcije, 'mapa_slika',   fullfile('..','slike'));
    f_mat   = getparam(opcije, 'datoteka_mat', 'osjetljivost.mat');

    fprintf('%s\n', repmat('=', 1, 72));
    fprintf('  ANALIZA OSJETLJIVOSTI\n');
    fprintf('%s\n', repmat('=', 1, 72));

    %% ================================================================
    %% REFERENTNI SLUCAJ
    %% ================================================================
    [PV0, ZG0, BAT0, INV0, EMS0] = korisnicko_sucelje();
    data = priprema_meteo_podataka();
    data = prosiri_meteo(data, INV0.n_god_analiza);

    fprintf('\n-- Referentna simulacija --\n');
    S0 = pokreni_simulaciju(PV0, ZG0, BAT0, INV0, EMS0, data);

    OS.ref.npv        = S0.rez.npv;
    OS.ref.npv_pv     = S0.rez.pv.npv;
    OS.ref.irr        = S0.rez.irr;
    OS.ref.npv_marg   = S0.rez.bat.npv_marginalni;
    OS.ref.self_suff  = S0.rez.self_suff;

    % Energetska razlucba po tarifnim razredima (osnova za analiticke pomete)
    EN = razluci_tarife(S0);
    OS.energija_po_tarifi = EN;

    % Kontrola: analiticki izracun mora reproducirati referentni NPV
    put_ref = putanja_tarife(INV0, INV0.n_god_analiza, ...
                             INV0.rast_cijene_kupnja, INV0.rast_cijene_prodaja);
    kontrola = financije_od_tarife(EN, put_ref, S0.rez, INV0, PV0, BAT0);
    OS.kontrola.npv_analiticki = kontrola.npv;
    OS.kontrola.odstupanje_EUR = kontrola.npv - S0.rez.npv;
    fprintf(['\n[Kontrola] NPV iz simulacije %.0f EUR, analiticki %.0f EUR, ' ...
             'odstupanje %.2f EUR\n'], S0.rez.npv, kontrola.npv, OS.kontrola.odstupanje_EUR);

    %% ================================================================
    %% 1. TEHNICKI POMETI (ponovno pokretanje simulacije)
    %% ================================================================
    fprintf('\n%s\n', repmat('-', 1, 72));
    fprintf('  1. POMET TEHNICKIH PARAMETARA\n');
    fprintf('%s\n', repmat('-', 1, 72));

    % --- 1a. Kapacitet baterije ---
    kWh_po_stanu = [0 0.5 1 2 3 4 6 8];
    OS.bat.kWh_po_stanu = kWh_po_stanu;
    OS.bat.kapacitet    = kWh_po_stanu * ZG0.broj_stanova;
    n_b = numel(kWh_po_stanu);
    [OS.bat.npv, OS.bat.npv_marg, OS.bat.self_suff, OS.bat.self_consump, ...
     OS.bat.efc_god, OS.bat.cijena_granicna, OS.bat.irr] = deal(nan(1, n_b));

    for i = 1:n_b
        if kWh_po_stanu(i) == 0
            OS.bat.npv(i)            = S0.rez.pv.npv;
            OS.bat.npv_marg(i)       = 0;
            OS.bat.self_suff(i)      = S0.rez.pv.self_suff;
            OS.bat.self_consump(i)   = S0.rez.pv.self_consump;
            OS.bat.efc_god(i)        = 0;
            OS.bat.cijena_granicna(i)= NaN;
            OS.bat.irr(i)            = S0.rez.pv.irr;
            fprintf('  baterija %4.1f kWh/stan (%3.0f kWh): NPV %+9.0f EUR (bez baterije)\n', ...
                    0, 0, OS.bat.npv(i));
            continue
        end
        BATi = BAT0;
        BATi.kWh_po_stanu  = kWh_po_stanu(i);
        BATi.kapacitet_kWh = kWh_po_stanu(i) * ZG0.broj_stanova;
        BATi.P_max_kW      = 0.5 * BATi.kapacitet_kWh;
        Si = tiho_pokreni(PV0, ZG0, BATi, INV0, EMS0, data);
        OS.bat.npv(i)             = Si.rez.npv;
        OS.bat.npv_marg(i)        = Si.rez.bat.npv_marginalni;
        OS.bat.self_suff(i)       = Si.rez.self_suff;
        OS.bat.self_consump(i)    = Si.rez.self_consump;
        OS.bat.efc_god(i)         = Si.baterija.ciklusi(end) / ...
                                    max(Si.baterija.vijek_ostvareni_god(end), 1e-6);
        OS.bat.cijena_granicna(i) = Si.rez.bat.cijena_granicna_EUR_kWh;
        OS.bat.irr(i)             = Si.rez.irr;
        fprintf(['  baterija %4.1f kWh/stan (%3.0f kWh): NPV %+9.0f EUR | ' ...
                 'marg. %+8.0f | SS %4.1f %% | EFC %3.0f/god | granicna %4.0f EUR/kWh\n'], ...
                kWh_po_stanu(i), BATi.kapacitet_kWh, OS.bat.npv(i), ...
                OS.bat.npv_marg(i), OS.bat.self_suff(i), OS.bat.efc_god(i), ...
                OS.bat.cijena_granicna(i));
    end

    % --- 1b. Povrsina PV sustava ---
    povrsine = [100 150 200 250 300 400 500 600];
    OS.pv.povrsina = povrsine;
    OS.pv.kWp      = povrsine * PV0.eff_stc;
    n_p = numel(povrsine);
    [OS.pv.npv, OS.pv.npv_samo_pv, OS.pv.self_suff, OS.pv.self_consump, ...
     OS.pv.lcoe, OS.pv.irr, OS.pv.udio_odbaceno] = deal(nan(1, n_p));

    fprintf('\n');
    for i = 1:n_p
        PVi = PV0;  PVi.povrsina_m2 = povrsine(i);
        Si = tiho_pokreni(PVi, ZG0, BAT0, INV0, EMS0, data);
        OS.pv.npv(i)           = Si.rez.npv;
        OS.pv.npv_samo_pv(i)   = Si.rez.pv.npv;
        OS.pv.self_suff(i)     = Si.rez.self_suff;
        OS.pv.self_consump(i)  = Si.rez.self_consump;
        OS.pv.lcoe(i)          = Si.rez.lcoe_pv;
        OS.pv.irr(i)           = Si.rez.irr;
        OS.pv.udio_odbaceno(i) = Si.rez.udio_odbaceno;
        napomena = '';
        if Si.rez.udio_odbaceno > 0.05
            napomena = sprintf('  <- predaja ogranicena (%.1f %% odbaceno)', ...
                               Si.rez.udio_odbaceno);
        end
        fprintf(['  PV %3.0f m2 (%5.1f kWp): NPV %+9.0f EUR | samo PV %+9.0f | ' ...
                 'SS %4.1f %% | SC %4.1f %% | LCOE %.4f%s\n'], ...
                povrsine(i), OS.pv.kWp(i), OS.pv.npv(i), OS.pv.npv_samo_pv(i), ...
                OS.pv.self_suff(i), OS.pv.self_consump(i), OS.pv.lcoe(i), napomena);
    end
    % Najveca povrsina pri kojoj ogranicenje predaje nije aktivno
    dopustene = povrsine(OS.pv.udio_odbaceno <= 0.05);
    if ~isempty(dopustene)
        OS.pv.povrsina_max_dopustena = max(dopustene);
        fprintf(['  Napomena: pri povrsinama iznad %.0f m2 nazivna snaga nadilazi ' ...
                 'prikljucnu snagu (%.0f kW),\n            pa predaja u mrezu postaje ' ...
                 'ogranicena i takva izvedba zahtijeva pojacanje prikljucka.\n'], ...
                OS.pv.povrsina_max_dopustena, EMS0.P_predaja_max_kW);
    end

    % --- 1c. Elektrifikacija grijanja ---
    % Toplinska pumpa dodaje potrosnju vezanu uz stupanj-sate grijanja, pa
    % mijenja i razinu i oblik godisnjeg profila. Za razliku od obicne
    % promjene razine potrosnje, dodana potrosnja smjestena je u zimske
    % mjesece, kada je proizvodnja najmanja.
    udjeli_tp = [0 0.25 0.50 0.75 1.00];
    OS.tp.udio = udjeli_tp;
    [OS.tp.npv, OS.tp.npv_pv, OS.tp.npv_marg, OS.tp.self_suff, ...
     OS.tp.self_consump, OS.tp.pot_god] = deal(nan(1, numel(udjeli_tp)));
    fprintf('\n');
    for i = 1:numel(udjeli_tp)
        ZGi = ZG0;  ZGi.udio_toplinske_pumpe = udjeli_tp(i);
        Si = tiho_pokreni(PV0, ZGi, BAT0, INV0, EMS0, data);
        OS.tp.npv(i)          = Si.rez.npv;
        OS.tp.npv_pv(i)       = Si.rez.pv.npv;
        OS.tp.npv_marg(i)     = Si.rez.bat.npv_marginalni;
        OS.tp.self_suff(i)    = Si.rez.self_suff;
        OS.tp.self_consump(i) = Si.rez.self_consump;
        OS.tp.pot_god(i)      = Si.rez.E_pot_ukup / Si.data.n_godina;
        fprintf(['  elektrificirano grijanje %3.0f %%: potrosnja %6.0f kWh/god | ' ...
                 'NPV %+9.0f | samo PV %+9.0f | marg. bat. %+8.0f | SS %4.1f %% | SC %4.1f %%\n'], ...
                100*udjeli_tp(i), OS.tp.pot_god(i), OS.tp.npv(i), OS.tp.npv_pv(i), ...
                OS.tp.npv_marg(i), OS.tp.self_suff(i), OS.tp.self_consump(i));
    end

    % --- 1d. Degradacija PV panela (opadanje efikasnosti opreme) ---
    degs = [0.003 0.005 0.007 0.010];
    OS.deg.stopa = degs;
    OS.deg.npv   = nan(1, numel(degs));
    fprintf('\n');
    for i = 1:numel(degs)
        PVi = PV0;  PVi.deg_godisnje = degs(i);
        Si = tiho_pokreni(PVi, ZG0, BAT0, INV0, EMS0, data);
        OS.deg.npv(i) = Si.rez.npv;
        fprintf('  degradacija PV %.1f %%/god: NPV %+9.0f EUR\n', 100*degs(i), OS.deg.npv(i));
    end

    %% ================================================================
    %% 2. FINANCIJSKI POMETI (analiticki)
    %% ================================================================
    fprintf('\n%s\n', repmat('-', 1, 72));
    fprintf('  2. POMET FINANCIJSKIH PARAMETARA\n');
    fprintf('%s\n', repmat('-', 1, 72));

    n = INV0.n_god_analiza;

    % --- 2a. Diskontna stopa ---
    stope = [0.03 0.04 0.05 0.06 0.07 0.08 0.10];
    OS.disk.stopa = stope;
    [OS.disk.npv, OS.disk.npv_pv, OS.disk.npv_marg] = deal(nan(1, numel(stope)));
    for i = 1:numel(stope)
        INVi = INV0;  INVi.diskontna_stopa = stope(i);
        F = financije_od_tarife(EN, put_ref, S0.rez, INVi, PV0, BAT0);
        OS.disk.npv(i)      = F.npv;
        OS.disk.npv_pv(i)   = F.npv_pv;
        OS.disk.npv_marg(i) = F.npv - F.npv_pv;
        fprintf('  diskontna stopa %4.1f %%: NPV %+9.0f EUR | samo PV %+9.0f | marg. bat. %+8.0f\n', ...
                100*stope(i), F.npv, F.npv_pv, OS.disk.npv_marg(i));
    end

    % --- 2b. Cijena baterije ---
    cijene_bat = [100 150 200 300 400 500 600];
    OS.cbat.cijena = cijene_bat;
    [OS.cbat.npv, OS.cbat.npv_marg] = deal(nan(1, numel(cijene_bat)));
    fprintf('\n');
    for i = 1:numel(cijene_bat)
        INVi = INV0;  INVi.cijena_bat_EUR_kWh = cijene_bat(i);
        F = financije_od_tarife(EN, put_ref, S0.rez, INVi, PV0, BAT0);
        OS.cbat.npv(i)      = F.npv;
        OS.cbat.npv_marg(i) = F.npv - F.npv_pv;
        fprintf('  cijena baterije %3.0f EUR/kWh: NPV %+9.0f EUR | marg. bat. %+8.0f EUR\n', ...
                cijene_bat(i), F.npv, OS.cbat.npv_marg(i));
    end

    % --- 2c. Rast tarife (kupnja i prodaja zajedno) ---
    rasti = [-0.02 -0.01 0 0.01 0.02 0.03 0.04 0.05 0.06];
    OS.rast.stopa = rasti;
    [OS.rast.npv, OS.rast.npv_pv, OS.rast.npv_marg] = deal(nan(1, numel(rasti)));
    fprintf('\n');
    for i = 1:numel(rasti)
        put = putanja_tarife(INV0, n, rasti(i), rasti(i));
        F = financije_od_tarife(EN, put, S0.rez, INV0, PV0, BAT0);
        OS.rast.npv(i)      = F.npv;
        OS.rast.npv_pv(i)   = F.npv_pv;
        OS.rast.npv_marg(i) = F.npv - F.npv_pv;
        fprintf('  rast tarife %+5.1f %%/god: NPV %+9.0f EUR | samo PV %+9.0f | marg. bat. %+8.0f\n', ...
                100*rasti(i), F.npv, F.npv_pv, OS.rast.npv_marg(i));
    end

    % --- 2d. Zamrznuta otkupna cijena (Ci) uz rast kupovne ---
    fprintf('\n');
    put_zamrz = putanja_tarife(INV0, n, INV0.rast_cijene_kupnja, 0);
    F = financije_od_tarife(EN, put_zamrz, S0.rez, INV0, PV0, BAT0);
    OS.ci_zamrznut.npv      = F.npv;
    OS.ci_zamrznut.npv_pv   = F.npv_pv;
    OS.ci_zamrznut.npv_marg = F.npv - F.npv_pv;
    fprintf(['  kupovna +3 %%/god, otkupna zamrznuta: NPV %+9.0f EUR | samo PV %+9.0f | ' ...
             'marg. bat. %+8.0f EUR\n'], F.npv, F.npv_pv, OS.ci_zamrznut.npv_marg);

    % --- 2e. Otkupni faktor (odnos otkupne i kupovne cijene) ---
    % Zakon vrednovanje viska vezuje uz cijenu koju kupac placa opskrbljivacu,
    % pa je odnos tih dviju cijena regulatorna velicina, a ne trzisna.
    k_otk = [0.30 0.40 0.49 0.60 0.70 0.80 0.90];
    OS.otkup.faktor = k_otk;
    [OS.otkup.npv, OS.otkup.npv_pv, OS.otkup.npv_marg] = deal(nan(1, numel(k_otk)));
    fprintf('\n');
    for i = 1:numel(k_otk)
        put = putanja_tarife(INV0, n, INV0.rast_cijene_kupnja, [], k_otk(i));
        F = financije_od_tarife(EN, put, S0.rez, INV0, PV0, BAT0);
        OS.otkup.npv(i)      = F.npv;
        OS.otkup.npv_pv(i)   = F.npv_pv;
        OS.otkup.npv_marg(i) = F.npv - F.npv_pv;
        napom = '';
        if abs(k_otk(i) - 0.49) < 0.005, napom = '  <- sadasnji odnos (HEP Ci)'; end
        if abs(k_otk(i) - 0.80) < 0.005, napom = '  <- vrijednost iz Zakona (0,8)'; end
        fprintf(['  otkupni faktor %.2f: NPV %+9.0f EUR | samo PV %+9.0f | ' ...
                 'marg. bat. %+8.0f%s\n'], k_otk(i), F.npv, F.npv_pv, ...
                OS.otkup.npv_marg(i), napom);
    end

    % --- 2f. Naknada na predanu energiju ---
    nakn = [0 0.01 0.02 0.03 0.04];
    OS.naknada.iznos = nakn;
    [OS.naknada.npv, OS.naknada.npv_pv, OS.naknada.npv_marg] = deal(nan(1, numel(nakn)));
    fprintf('\n');
    for i = 1:numel(nakn)
        put = putanja_tarife(INV0, n, INV0.rast_cijene_kupnja, ...
                             INV0.rast_cijene_prodaja, [], nakn(i));
        F = financije_od_tarife(EN, put, S0.rez, INV0, PV0, BAT0);
        OS.naknada.npv(i)      = F.npv;
        OS.naknada.npv_pv(i)   = F.npv_pv;
        OS.naknada.npv_marg(i) = F.npv - F.npv_pv;
        fprintf(['  naknada na predaju %.3f EUR/kWh: NPV %+9.0f EUR | samo PV %+9.0f | ' ...
                 'marg. bat. %+8.0f\n'], nakn(i), F.npv, F.npv_pv, OS.naknada.npv_marg(i));
    end
    % Naknada pri kojoj baterija postaje isplativa
    OS.naknada.prag_isplativosti = nula_po_naknadi(EN, S0.rez, INV0, PV0, BAT0, n);
    if ~isnan(OS.naknada.prag_isplativosti)
        fprintf('  Naknada pri kojoj baterija postaje isplativa: %.4f EUR/kWh\n', ...
                OS.naknada.prag_isplativosti);
    else
        fprintf('  Baterija ne postaje isplativa ni pri najvecoj razmatranoj naknadi.\n');
    end

    % --- 2g. Granica rentabilnosti po rastu tarife ---
    OS.granica.rast_npv_nula    = nula_po_rastu(EN, S0.rez, INV0, PV0, BAT0, n, 'pv_bat');
    OS.granica.rast_npv_nula_pv = nula_po_rastu(EN, S0.rez, INV0, PV0, BAT0, n, 'pv');
    fprintf('\n  Granica rentabilnosti (NPV = 0):\n');
    fprintf('    PV + baterija: rast tarife %+.2f %%/god\n', 100*OS.granica.rast_npv_nula);
    fprintf('    samo PV      : rast tarife %+.2f %%/god\n', 100*OS.granica.rast_npv_nula_pv);

    %% ================================================================
    %% 3. TORNADO DIJAGRAM
    %% ================================================================
    fprintf('\n%s\n', repmat('-', 1, 72));
    fprintf('  3. TORNADO - UTJECAJ POJEDINOG PARAMETRA NA NPV\n');
    fprintf('%s\n', repmat('-', 1, 72));

    OS.tornado = tornado(EN, S0, put_ref, PV0, ZG0, BAT0, INV0, EMS0, data);
    for i = 1:numel(OS.tornado.ime)
        fprintf('  %-28s %+9.0f .. %+9.0f EUR   (raspon %8.0f)\n', ...
                OS.tornado.ime{i}, OS.tornado.npv_lo(i), OS.tornado.npv_hi(i), ...
                OS.tornado.raspon(i));
    end

    %% ================================================================
    %% 4. STOHASTIKA CIJENE TARIFE (MONTE CARLO)
    %% ================================================================
    fprintf('\n%s\n', repmat('-', 1, 72));
    fprintf('  4. STOHASTIKA TARIFE - MONTE CARLO (%d putanja)\n', n_mc);
    fprintf('%s\n', repmat('-', 1, 72));

    rng(ZG0.sjeme_rng, 'twister');
    mu_log  = log(1 + INV0.rast_cijene_kupnja) - 0.5*sig_tar^2;
    npv_mc     = nan(n_mc, 1);
    npv_mc_pv  = nan(n_mc, 1);
    marg_mc    = nan(n_mc, 1);
    razina_mc  = nan(n_mc, 1);
    n_prekrsaj = 0;

    for k = 1:n_mc
        z1 = randn(n, 1);
        z2 = rho*z1 + sqrt(1 - rho^2)*randn(n, 1);
        g_kup = exp(mu_log + sig_tar*z1) - 1;
        g_pro = exp(mu_log + sig_tar*z2) - 1;
        put = putanja_tarife_vektor(INV0, g_kup, g_pro);
        F = financije_od_tarife(EN, put, S0.rez, INV0, PV0, BAT0);
        npv_mc(k)    = F.npv;
        npv_mc_pv(k) = F.npv_pv;
        marg_mc(k)   = F.npv - F.npv_pv;
        razina_mc(k) = put.VT(end) / put.VT(1);
        n_prekrsaj   = n_prekrsaj + F.prekrsaj_odluke;
    end

    OS.mc.npv        = npv_mc;
    OS.mc.npv_pv     = npv_mc_pv;
    OS.mc.npv_marg   = marg_mc;
    OS.mc.sigma      = sig_tar;
    OS.mc.rho        = rho;
    OS.mc.n          = n_mc;
    OS.mc.p_negativ  = mean(npv_mc < 0);
    OS.mc.p_negativ_pv = mean(npv_mc_pv < 0);
    OS.mc.p_bat_isplativa = mean(marg_mc > 0);
    OS.mc.kvantili   = quantile(npv_mc, [0.05 0.25 0.50 0.75 0.95]);
    OS.mc.kvantili_pv = quantile(npv_mc_pv, [0.05 0.25 0.50 0.75 0.95]);
    OS.mc.udio_prekrsaja = n_prekrsaj / (n_mc * n);

    fprintf('  Volatilnost rasta tarife: %.1f %%/god, korelacija kupnja-prodaja %.2f\n', ...
            100*sig_tar, rho);
    fprintf('  NPV (PV + baterija): medijan %+.0f EUR, 5. pct %+.0f, 95. pct %+.0f\n', ...
            OS.mc.kvantili(3), OS.mc.kvantili(1), OS.mc.kvantili(5));
    fprintf('  NPV (samo PV)      : medijan %+.0f EUR, 5. pct %+.0f, 95. pct %+.0f\n', ...
            OS.mc.kvantili_pv(3), OS.mc.kvantili_pv(1), OS.mc.kvantili_pv(5));
    fprintf('  P(NPV < 0): PV + baterija %.2f %%, samo PV %.2f %%\n', ...
            100*OS.mc.p_negativ, 100*OS.mc.p_negativ_pv);
    fprintf('  P(baterija povecava NPV): %.2f %%\n', 100*OS.mc.p_bat_isplativa);
    fprintf('  Udio godina s promijenjenom odlukom EMS-a: %.3f %%\n', ...
            100*OS.mc.udio_prekrsaja);
    if OS.mc.udio_prekrsaja > 0.01
        fprintf(['  UPOZORENJE: u dijelu putanja odnos tarifa mijenja odluku EMS-a,\n' ...
                 '  pa analiticka procjena za te putanje nije egzaktna.\n']);
    end

    %% ================================================================
    %% 5. DVODIMENZIONALNA GRANICA: cijena baterije x rast tarife
    %% ================================================================
    c_grid = linspace(100, 600, 26);
    r_grid = linspace(0, 0.06, 25);
    M = nan(numel(r_grid), numel(c_grid));
    for a = 1:numel(r_grid)
        put = putanja_tarife(INV0, n, r_grid(a), r_grid(a));
        for b = 1:numel(c_grid)
            INVi = INV0;  INVi.cijena_bat_EUR_kWh = c_grid(b);
            F = financije_od_tarife(EN, put, S0.rez, INVi, PV0, BAT0);
            M(a,b) = F.npv - F.npv_pv;
        end
    end
    OS.mreza.cijena_bat = c_grid;
    OS.mreza.rast       = r_grid;
    OS.mreza.npv_marg   = M;

    %% ================================================================
    %% GRAFIKE
    %% ================================================================
    figs = crtaj_osjetljivost(OS);

    if spremi
        if ~exist(mapa, 'dir'), mkdir(mapa); end
        imena = {'osj_dimenzioniranje','osj_financijski','osj_regulativa', ...
                 'osj_tornado','osj_montecarlo'};
        for i = 1:min(numel(figs), numel(imena))
            exportgraphics(figs(i), fullfile(mapa, ['sim_' imena{i} '.pdf']), ...
                           'ContentType','vector', 'Resolution',300);
        end
        fprintf('\n  Spremljeno %d slika u mapu: %s\n', min(numel(figs),numel(imena)), mapa);
    end

    if ~isempty(f_mat)
        save(f_mat, 'OS', '-v7.3');
        fprintf('  Rezultati spremljeni u: %s\n', f_mat);
    end

    fprintf('%s\n', repmat('=', 1, 72));
end


% ====================================================================
function S = tiho_pokreni(PV, ZG, BAT, INV, EMS, data)
% Pokrece simulaciju bez ispisa modula u konzolu.
    T = evalc('S = pokreni_simulaciju(PV, ZG, BAT, INV, EMS, data);');  %#ok<NASGU>
end


% ====================================================================
function EN = razluci_tarife(S)
% RAZLUCI_TARIFE - Godisnja energija razlucena po tarifnim razredima.
%
% Buduci da razina tarife ne mijenja raspored punjenja i praznjenja (vidjeti
% uvodnu napomenu), ove kolicine su dovoljne za egzaktan izracun financija
% pri proizvoljnoj putanji tarife.

    je_VT = S.cij_detalji.je_VT;
    gl    = findgroups(year(S.data.time));

    imp_b = max(0, -S.P_mreza_kW);          % preuzeto iz mreze, PV + baterija
    exp_b = max(0,  S.P_mreza_kW);          % predano u mrezu, PV + baterija
    imp_p = max(0, -S.rez.P_mreza_pv_kW);   % preuzeto, samo PV
    exp_p = max(0,  S.rez.P_mreza_pv_kW);   % predano, samo PV

    EN.pot_VT = accumarray(gl, S.P_pot_kW .*  je_VT);
    EN.pot_NT = accumarray(gl, S.P_pot_kW .* ~je_VT);

    EN.kup_VT = accumarray(gl, imp_b .*  je_VT);
    EN.kup_NT = accumarray(gl, imp_b .* ~je_VT);
    EN.pro_VT = accumarray(gl, exp_b .*  je_VT);
    EN.pro_NT = accumarray(gl, exp_b .* ~je_VT);

    EN.kup_VT_pv = accumarray(gl, imp_p .*  je_VT);
    EN.kup_NT_pv = accumarray(gl, imp_p .* ~je_VT);
    EN.pro_VT_pv = accumarray(gl, exp_p .*  je_VT);
    EN.pro_NT_pv = accumarray(gl, exp_p .* ~je_VT);

    EN.E_pv_god  = accumarray(gl, S.P_pv_kW);
    EN.n_god     = numel(EN.pot_VT);
end


% ====================================================================
function put = putanja_tarife(INV, n, rast_kup, rast_pro, k_otkup, nakn_pred)
% Deterministicki niz tarifa s konstantnim godisnjim rastom.
%
% k_otkup   : (opcionalno) otkupni faktor; ako se zada, otkupne cijene
%             racunaju se kao k_otkup * kupovna cijena iste tarife, umjesto
%             iz zadanih vrijednosti Ci
% nakn_pred : (opcionalno) naknada na predanu energiju [EUR/kWh]
    g = (0:n-1)';
    put.VT = INV.VT_kupnja * (1 + rast_kup).^g;
    put.NT = INV.NT_kupnja * (1 + rast_kup).^g;

    if nargin >= 5 && ~isempty(k_otkup)
        put.CiVT = k_otkup * put.VT;
        put.CiNT = k_otkup * put.NT;
    else
        put.CiVT = INV.CiVT * (1 + rast_pro).^g;
        put.CiNT = INV.CiNT * (1 + rast_pro).^g;
    end

    if nargin >= 6 && ~isempty(nakn_pred)
        put.naknada_predaja = nakn_pred * (1 + rast_kup).^g;
    else
        put.naknada_predaja = zeros(n, 1);
    end
end


% ====================================================================
function put = putanja_tarife_vektor(INV, g_kup, g_pro)
% Putanja tarife iz niza godisnjih stopa rasta (prva godina = razina cjenika).
    f_kup = cumprod([1; 1 + g_kup(1:end-1)]);
    f_pro = cumprod([1; 1 + g_pro(1:end-1)]);
    put.VT   = INV.VT_kupnja * f_kup;
    put.NT   = INV.NT_kupnja * f_kup;
    put.CiVT = INV.CiVT      * f_pro;
    put.CiNT = INV.CiNT      * f_pro;
end


% ====================================================================
function F = financije_od_tarife(EN, put, rez0, INV, PV, BAT)
% FINANCIJE_OD_TARIFE - NPV i ostali pokazatelji za zadanu putanju tarife.
%
% Energetske kolicine (EN) dolaze iz provedene simulacije, a cijene iz
% putanje (put). Troskovi odrzavanja i zamjene racunaju se iz parametara.

    n  = INV.n_god_analiza;
    r  = INV.diskontna_stopa;
    ns = min(EN.n_god, n);
    g  = (1:n)';

    % --- Godisnji financijski rezultat po scenarijima ---
    tros_ref = EN.pot_VT(1:ns).*put.VT(1:ns) + EN.pot_NT(1:ns).*put.NT(1:ns);

    % Naknada na predanu energiju (0 ako nije zadana)
    if isfield(put, 'naknada_predaja')
        nk = put.naknada_predaja(1:ns);
    else
        nk = zeros(ns, 1);
    end

    fin_bat = EN.pro_VT(1:ns).*(put.CiVT(1:ns) - nk) ...
            + EN.pro_NT(1:ns).*(put.CiNT(1:ns) - nk) ...
            - EN.kup_VT(1:ns).*put.VT(1:ns) - EN.kup_NT(1:ns).*put.NT(1:ns);
    fin_pv  = EN.pro_VT_pv(1:ns).*(put.CiVT(1:ns) - nk) ...
            + EN.pro_NT_pv(1:ns).*(put.CiNT(1:ns) - nk) ...
            - EN.kup_VT_pv(1:ns).*put.VT(1:ns) - EN.kup_NT_pv(1:ns).*put.NT(1:ns);

    ustede    = zeros(n,1);  ustede(1:ns)    = fin_bat + tros_ref;
    ustede_pv = zeros(n,1);  ustede_pv(1:ns) = fin_pv  + tros_ref;
    if ns < n
        f_ext = (1 + INV.rast_cijene_kupnja) * (1 - PV.deg_godisnje);
        for k = ns+1:n
            ustede(k)    = ustede(k-1)    * f_ext;
            ustede_pv(k) = ustede_pv(k-1) * f_ext;
        end
    end

    % --- Investicija ---
    inv_pv  = rez0.investicija.pv_kWp * INV.cijena_pv_EUR_kWp;
    inv_bat = rez0.investicija.bat_kWh * INV.cijena_bat_EUR_kWh;
    inv_tot = (inv_pv + inv_bat) * (1 + INV.udio_montaze);
    inv_pv_samo = inv_pv * (1 + INV.udio_montaze);

    % --- Odrzavanje ---
    f_infl = (1 + INV.inflacija_odrzavanja).^((0:n-1)');
    odrz    = (inv_pv*INV.odrzavanje_pv + inv_bat*INV.odrzavanje_bat) * f_infl;
    odrz_pv = (inv_pv*INV.odrzavanje_pv) * f_infl;

    % --- Zamjena baterije (godine iz simulacije) ---
    zam = zeros(n,1);
    gz  = rez0.godine_zamjene_bat;
    for k = 1:numel(gz)
        if gz(k) >= 1 && gz(k) <= n
            zam(gz(k)) = zam(gz(k)) + inv_bat * (1 - INV.pad_cijene_bat)^(gz(k)-1);
        end
    end

    % --- NPV ---
    df      = 1 ./ (1 + r).^g;
    neto    = ustede - odrz - zam;
    neto_pv = ustede_pv - odrz_pv;
    F.npv    = sum(neto .* df)    - inv_tot;
    F.npv_pv = sum(neto_pv .* df) - inv_pv_samo;
    F.ustede = ustede;
    F.neto   = neto;

    % --- Provjera je li odnos tarifa promijenio odluku EMS-a ---
    % Referentna odluka: pohrana se preferira ako eta_rt*VT > CiVT (i > CiNT).
    eta_rt = 0.92;
    F.prekrsaj_odluke = sum(eta_rt*put.VT(1:ns) <= put.CiVT(1:ns));
end


% ====================================================================
function r0 = nula_po_rastu(EN, rez0, INV, PV, BAT, n, scenarij)
% Rast tarife pri kojem NPV postaje nula (granica rentabilnosti).
    f = @(rr) npv_za_rast(EN, rez0, INV, PV, BAT, n, rr, scenarij);
    lo = -0.20;  hi = 0.15;
    if sign(f(lo)) == sign(f(hi))
        r0 = NaN;
        return
    end
    r0 = fzero(f, [lo hi]);
end

function nk = nula_po_naknadi(EN, rez0, INV, PV, BAT, n)
% Naknada na predanu energiju pri kojoj marginalni NPV baterije postaje nula.
% Visa naknada snizuje vrijednost prodaje viska, pa pohrana postaje
% razmjerno vrednija.
    f = @(x) marg_za_naknadu(EN, rez0, INV, PV, BAT, n, x);
    lo = 0;  hi = 0.20;
    if sign(f(lo)) == sign(f(hi))
        nk = NaN;
        return
    end
    nk = fzero(f, [lo hi]);
end

function v = marg_za_naknadu(EN, rez0, INV, PV, BAT, n, x)
    put = putanja_tarife(INV, n, INV.rast_cijene_kupnja, ...
                         INV.rast_cijene_prodaja, [], x);
    F = financije_od_tarife(EN, put, rez0, INV, PV, BAT);
    v = F.npv - F.npv_pv;
end

% ====================================================================
function v = npv_za_rast(EN, rez0, INV, PV, BAT, n, rr, scenarij)
    put = putanja_tarife(INV, n, rr, rr);
    F = financije_od_tarife(EN, put, rez0, INV, PV, BAT);
    if strcmp(scenarij, 'pv'), v = F.npv_pv; else, v = F.npv; end
end


% ====================================================================
function TN = tornado(EN, S0, put_ref, PV0, ZG0, BAT0, INV0, EMS0, data)
% TORNADO - Raspon NPV-a pri pojedinacnoj promjeni svakog parametra.
%
% Financijski parametri obradjuju se analiticki, a tehnicki ponovnim
% pokretanjem simulacije.

    n = INV0.n_god_analiza;
    ime = {};  lo = [];  hi = [];  lo_pv = [];  hi_pv = [];

    % --- Analiticki (financijski) ---
    fin_var = { ...
        'Diskontna stopa 3-8 %',        'diskontna_stopa',       0.03, 0.08; ...
        'Cijena PV 600-900 EUR/kWp',    'cijena_pv_EUR_kWp',      600,  900; ...
        'Cijena bat. 200-600 EUR/kWh',  'cijena_bat_EUR_kWh',     200,  600; ...
        'Održavanje PV 0,25-1 %',       'odrzavanje_pv',        0.0025, 0.01; ...
        'Udio montaže 5-20 %',          'udio_montaze',          0.05, 0.20};
    for i = 1:size(fin_var,1)
        INVa = INV0;  INVa.(fin_var{i,2}) = fin_var{i,3};
        INVb = INV0;  INVb.(fin_var{i,2}) = fin_var{i,4};
        Fa = financije_od_tarife(EN, put_ref, S0.rez, INVa, PV0, BAT0);
        Fb = financije_od_tarife(EN, put_ref, S0.rez, INVb, PV0, BAT0);
        ime{end+1} = fin_var{i,1};                                  %#ok<AGROW>
        lo(end+1)    = Fa.npv;     hi(end+1)    = Fb.npv;           %#ok<AGROW>
        lo_pv(end+1) = Fa.npv_pv;  hi_pv(end+1) = Fb.npv_pv;        %#ok<AGROW>
    end

    % --- Rast tarife ---
    Fa = financije_od_tarife(EN, putanja_tarife(INV0,n,0.00,0.00), S0.rez, INV0, PV0, BAT0);
    Fb = financije_od_tarife(EN, putanja_tarife(INV0,n,0.05,0.05), S0.rez, INV0, PV0, BAT0);
    ime{end+1} = 'Rast tarife 0-5 %/god';
    lo(end+1)    = Fa.npv;     hi(end+1)    = Fb.npv;
    lo_pv(end+1) = Fa.npv_pv;  hi_pv(end+1) = Fb.npv_pv;

    % --- Otkupni faktor ---
    r0 = INV0.rast_cijene_kupnja;
    Fa = financije_od_tarife(EN, putanja_tarife(INV0,n,r0,[],0.40), S0.rez, INV0, PV0, BAT0);
    Fb = financije_od_tarife(EN, putanja_tarife(INV0,n,r0,[],0.80), S0.rez, INV0, PV0, BAT0);
    ime{end+1} = 'Otkupni faktor 0,4-0,8';
    lo(end+1)    = Fa.npv;     hi(end+1)    = Fb.npv;
    lo_pv(end+1) = Fa.npv_pv;  hi_pv(end+1) = Fb.npv_pv;

    % --- Naknada na predanu energiju ---
    Fa = financije_od_tarife(EN, putanja_tarife(INV0,n,r0,INV0.rast_cijene_prodaja,[],0.00), ...
                             S0.rez, INV0, PV0, BAT0);
    Fb = financije_od_tarife(EN, putanja_tarife(INV0,n,r0,INV0.rast_cijene_prodaja,[],0.03), ...
                             S0.rez, INV0, PV0, BAT0);
    ime{end+1} = 'Naknada na predaju 0-0,03 EUR/kWh';
    lo(end+1)    = Fa.npv;     hi(end+1)    = Fb.npv;
    lo_pv(end+1) = Fa.npv_pv;  hi_pv(end+1) = Fb.npv_pv;

    % --- Tehnicki (ponovno pokretanje) ---
    PVa = PV0;  PVa.deg_godisnje = 0.003;
    PVb = PV0;  PVb.deg_godisnje = 0.010;
    Sa = tiho_pokreni(PVa, ZG0, BAT0, INV0, EMS0, data);
    Sb = tiho_pokreni(PVb, ZG0, BAT0, INV0, EMS0, data);
    ime{end+1} = 'Degradacija PV 0,3-1 %/god';
    lo(end+1)    = Sa.rez.npv;     hi(end+1)    = Sb.rez.npv;
    lo_pv(end+1) = Sa.rez.pv.npv;  hi_pv(end+1) = Sb.rez.pv.npv;

    ZGa = ZG0;  ZGa.kWh_stan_god = 2800;
    ZGb = ZG0;  ZGb.kWh_stan_god = 4200;
    Sa = tiho_pokreni(PV0, ZGa, BAT0, INV0, EMS0, data);
    Sb = tiho_pokreni(PV0, ZGb, BAT0, INV0, EMS0, data);
    ime{end+1} = 'Potrošnja 2800-4200 kWh/stan';
    lo(end+1)    = Sa.rez.npv;     hi(end+1)    = Sb.rez.npv;
    lo_pv(end+1) = Sa.rez.pv.npv;  hi_pv(end+1) = Sb.rez.pv.npv;

    % Poredak je zajednicki za oba scenarija, prema rasponu punog sustava,
    % kako bi se dva dijagrama mogla usporedjivati redak po redak.
    raspon    = abs(hi - lo);
    raspon_pv = abs(hi_pv - lo_pv);
    [~, ord] = sort(raspon, 'ascend');
    TN.ime        = ime(ord);
    TN.npv_lo     = lo(ord);
    TN.npv_hi     = hi(ord);
    TN.raspon     = raspon(ord);
    TN.npv_ref    = S0.rez.npv;
    TN.npv_lo_pv  = lo_pv(ord);
    TN.npv_hi_pv  = hi_pv(ord);
    TN.raspon_pv  = raspon_pv(ord);
    TN.npv_ref_pv = S0.rez.pv.npv;
end


% ====================================================================
function val = getparam(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
