function [P_kW, detalji] = model_potrosaca_nko(data, broj_stanova, params)
% MODEL_POTROSACA_NKO - Stohasticki model potrosnje visestambene zgrade
%
% Potrosnja se gradi na razini pojedinog stana, a profil zgrade nastaje
% zbrajanjem stanova. Time agregacijski efekt (izgladjivanje vrsnih
% vrijednosti) proizlazi iz same strukture modela, a ne iz nametnute
% formule za standardnu devijaciju.
%
% Implementira:
%   - cetiri arhetipa dnevnog profila (varijacije u nacinu zivota)
%   - slucajni pomak faze dnevnog profila po stanu
%   - lognormalnu raspodjelu godisnje potrosnje medju stanovima
%   - razliku radni dan / vikend
%   - sezonske koeficijente (HEP NKO, kontinentalna Hrvatska)
%   - korekciju prema temperaturi (grijanje i hladjenje)
%   - rezidualne slucajne siljke (uklapanje velikih trosila)
%   - kalibraciju na zadanu prosjecnu godisnju potrosnju po stanu
%
% ULAZI:
%   data         : struct s poljima .time, .T, .n_godina
%   broj_stanova : broj stambenih jedinica u zgradi
%   params       : (opcionalno) struct s parametrima
%
% IZLAZI:
%   P_kW    : [N x 1] satna snaga potrosnje zgrade [kW] (dt = 1 h -> kWh/h = kW)
%   detalji : struct s komponentama potrosnje i statistikom

    if nargin < 3, params = struct(); end

    %% --- PARAMETRI ---
    kWh_stan_god = getparam(params, 'kWh_stan_god', 3500);  % [kWh/god/stan]

    T_ref_grijanje  = getparam(params, 'T_ref_grijanje',  15.5);  % [C] baza za HDH
    T_ref_hladjenje = getparam(params, 'T_ref_hladjenje', 22.0);  % [C] baza za CDH
    f_grijanje      = getparam(params, 'f_grijanje',      0.08);
    f_hladjenje     = getparam(params, 'f_hladjenje',     0.04);

    sigma_stan   = getparam(params, 'sigma_stan',   0.25);
    pomak_faze_h = getparam(params, 'pomak_faze_h', 2.0);
    sjeme        = getparam(params, 'sjeme_rng',    42);

    sigma_rezid  = getparam(params, 'sigma_rezidualna', 0.10);  % rezidualni sum po stanu

    t = data.time(:);
    T = data.T(:);
    N = numel(t);

    %% --- SEZONSKI KOEFICIJENTI (HEP NKO, kontinentalna Hrvatska) ---
    % Udio godisnje potrosnje po mjesecu, suma = 1
    mj_koef = [0.0965, 0.0858, 0.0886, 0.0795, 0.0788, 0.0755, ...
               0.0793, 0.0770, 0.0741, 0.0832, 0.0841, 0.0976];
    mj_koef = mj_koef / sum(mj_koef);

    %% --- ARHETIPSKI DNEVNI PROFILI ---
    % Svaki red je normalizirani dnevni profil (suma = 1) za sate 00-23.
    % Redoslijed: zaposleni par, obitelj s djecom, stariji clanovi, samac.

    % Radni dan
    prof_rdn = [ ...
        % 00     01     02     03     04     05     06     07     08     09     10     11
        0.024, 0.019, 0.017, 0.016, 0.018, 0.030, 0.055, 0.080, 0.070, 0.038, 0.030, 0.028, ...
        0.026, 0.026, 0.030, 0.040, 0.058, 0.082, 0.098, 0.105, 0.088, 0.065, 0.042, 0.025; ...
        0.026, 0.021, 0.018, 0.017, 0.019, 0.028, 0.050, 0.075, 0.072, 0.045, 0.038, 0.040, ...
        0.045, 0.042, 0.045, 0.055, 0.068, 0.085, 0.092, 0.090, 0.072, 0.055, 0.038, 0.024; ...
        0.028, 0.022, 0.019, 0.018, 0.019, 0.026, 0.040, 0.055, 0.062, 0.058, 0.055, 0.062, ...
        0.070, 0.060, 0.050, 0.048, 0.055, 0.068, 0.072, 0.065, 0.050, 0.038, 0.030, 0.030; ...
        0.038, 0.030, 0.024, 0.020, 0.018, 0.020, 0.030, 0.045, 0.052, 0.040, 0.030, 0.028, ...
        0.028, 0.028, 0.030, 0.035, 0.045, 0.060, 0.072, 0.085, 0.092, 0.080, 0.062, 0.038];

    % Vikend
    prof_vkd = [ ...
        0.032, 0.026, 0.021, 0.018, 0.018, 0.022, 0.030, 0.045, 0.062, 0.075, 0.072, 0.062, ...
        0.055, 0.050, 0.048, 0.052, 0.062, 0.075, 0.085, 0.090, 0.078, 0.060, 0.042, 0.028; ...
        0.030, 0.024, 0.020, 0.018, 0.019, 0.023, 0.032, 0.048, 0.065, 0.078, 0.075, 0.068, ...
        0.062, 0.055, 0.052, 0.055, 0.062, 0.072, 0.080, 0.082, 0.070, 0.055, 0.040, 0.027; ...
        0.028, 0.023, 0.019, 0.018, 0.019, 0.025, 0.036, 0.052, 0.062, 0.062, 0.060, 0.065, ...
        0.070, 0.060, 0.052, 0.050, 0.055, 0.066, 0.070, 0.062, 0.050, 0.038, 0.030, 0.028; ...
        0.045, 0.036, 0.028, 0.022, 0.019, 0.019, 0.024, 0.032, 0.042, 0.052, 0.058, 0.055, ...
        0.050, 0.046, 0.044, 0.046, 0.052, 0.062, 0.072, 0.082, 0.085, 0.075, 0.060, 0.044];

    prof_rdn = prof_rdn ./ sum(prof_rdn, 2);
    prof_vkd = prof_vkd ./ sum(prof_vkd, 2);
    n_arh = size(prof_rdn, 1);

    %% --- DODJELA SVOJSTAVA STANOVIMA ---
    rng(sjeme, 'twister');

    arh_stan = mod(0:broj_stanova-1, n_arh) + 1;          % ravnomjerna raspodjela arhetipova
    arh_stan = arh_stan(randperm(broj_stanova));          % slucajni razmjestaj po stanovima

    % Pomak faze dnevnog profila (cjelobrojni broj sati)
    pomak_stan = round((rand(1, broj_stanova) * 2 - 1) * pomak_faze_h);

    % Godisnja potrosnja po stanu: lognormalna, normalizirana na zadani prosjek
    mu_ln  = -0.5 * log(1 + sigma_stan^2);
    sig_ln = sqrt(log(1 + sigma_stan^2));
    w_stan = exp(mu_ln + sig_ln * randn(1, broj_stanova));
    w_stan = w_stan / mean(w_stan);                       % prosjek tocno 1
    E_stan = w_stan * kWh_stan_god;                       % [kWh/god] po stanu

    %% --- AGREGIRANI DNEVNI PROFIL ZGRADE ---
    % Zbroj po stanovima ovisi samo o tipu dana i satu, pa se izracunava
    % unaprijed kao matrica 2 x 24 (radni dan / vikend).
    Agg = zeros(2, 24);
    for j = 1:broj_stanova
        idx_h = mod((0:23) - pomak_stan(j), 24) + 1;      % pomaknuti profil
        Agg(1, :) = Agg(1, :) + E_stan(j) * prof_rdn(arh_stan(j), idx_h);
        Agg(2, :) = Agg(2, :) + E_stan(j) * prof_vkd(arh_stan(j), idx_h);
    end

    %% --- VREMENSKI INDEKSI ---
    mj  = month(t);
    h   = hour(t) + 1;
    dow = weekday(t);                       % 1 = nedjelja, 7 = subota
    tip = ones(N, 1);                       % 1 = radni dan
    tip(dow == 1 | dow == 7) = 2;           % 2 = vikend

    n_dana_mj = eomday(year(t), mj);

    %% --- TEMPERATURNA KOREKCIJA ---
    % HDH/CDH preraspodjeljuju potrosnju kroz godinu. Buduci da se ukupna
    % godisnja potrosnja naknadno kalibrira na zadanu vrijednost, korekcija
    % mijenja oblik godisnjeg profila, a ne njegovu razinu.
    HDH = max(0, T_ref_grijanje  - T);
    CDH = max(0, T - T_ref_hladjenje);
    kappa_T = 1 + f_grijanje * (HDH / 8.0) + f_hladjenje * (CDH / 5.0);
    kappa_T = min(kappa_T, 2.5);

    %% --- BAZNA POTROSNJA ---
    idx_lin = sub2ind(size(Agg), tip, h);
    P_baza  = mj_koef(mj)' .* Agg(idx_lin) ./ n_dana_mj .* kappa_T;
    P_baza  = P_baza(:);

    %% --- REZIDUALNI SUM I SILJCI ---
    % Rezidualni sum predstavlja slucajnost uklapanja pojedinih trosila koja
    % nije opisana arhetipskim profilom. Agregacija po stanovima vec je
    % sadrzana u baznom profilu, pa se sum skalira s 1/sqrt(N).
    sigma_zgrada = sigma_rezid / sqrt(max(broj_stanova, 1));
    sum_rel = randn(N, 1) * sigma_zgrada;
    P_sum   = P_baza .* sum_rel;

    % Siljci: vjerojatnost raste s relativnim opterecenjem u satu
    p_rel_h  = Agg(idx_lin)' / max(Agg(:));
    p_rel_h  = p_rel_h(:);
    vj       = 0.015 * p_rel_h * sqrt(broj_stanova);
    je_siljak = rand(N, 1) < vj;
    P_siljak = zeros(N, 1);
    P_siljak(je_siljak) = rand(sum(je_siljak), 1) * min(broj_stanova * 0.3, 10.0);

    %% --- ELEKTRIFICIRANO GRIJANJE (opcionalno) ---
    % Toplinska pumpa dodaje potrosnju razmjernu stupanj-satima grijanja, pa
    % se ona prirodno smjesta u hladne sate i zimske mjesece. Parametar
    % udio_toplinske_pumpe zadaje koliki se udio bazne godisnje potrosnje
    % dodaje na ime grijanja (0 = bez elektrificiranog grijanja).
    udio_tp = getparam(params, 'udio_toplinske_pumpe', 0);
    P_tp = zeros(N, 1);
    if udio_tp > 0
        if sum(HDH) > 0
            P_tp = HDH / sum(HDH) * (udio_tp * sum(P_baza));
        end
    end

    %% --- UKUPNO I KALIBRACIJA ---
    P_sirovo = P_baza + P_sum + P_siljak + P_tp;
    P_min    = 0.05 * broj_stanova / 60;              % minimalna trajna potrosnja
    P_sirovo = max(P_min, P_sirovo);

    n_god = getfield_default(data, 'n_godina', years(t(end) - t(1)));
    if n_god <= 0, n_god = 1; end

    kWh_stan_sirovo = sum(P_sirovo) / broj_stanova / n_god;
    f_kalib = (kWh_stan_god * (1 + udio_tp)) / kWh_stan_sirovo;
    P_kW    = P_sirovo * f_kalib;

    %% --- STATISTIKE ---
    detalji.P_baza      = P_baza  * f_kalib;
    detalji.P_temp      = P_baza  * f_kalib .* (1 - 1 ./ kappa_T);
    detalji.P_siljak    = P_siljak * f_kalib;
    detalji.P_grijanje  = P_tp * f_kalib;
    detalji.udio_tp     = udio_tp;
    detalji.kappa_T     = kappa_T;
    detalji.f_kalibracije = f_kalib;
    detalji.ukupno_kWh  = sum(P_kW);
    detalji.max_kW      = max(P_kW);
    detalji.kWh_stan    = sum(P_kW) / broj_stanova / n_god;
    detalji.arhetip     = arh_stan;
    detalji.pomak_faze  = pomak_stan;
    detalji.E_stan_god  = E_stan;
    detalji.imena_arhetipova = {'zaposleni par', 'obitelj s djecom', ...
                               'stariji clanovi', 'samac'};

    fprintf(['[Potrosac] Stanova: %d | po stanu %.0f kWh/god (ciljano %.0f, ' ...
             'faktor kalibracije %.3f) | vrsna snaga %.1f kW (%.2f kW/stan)\n'], ...
            broj_stanova, detalji.kWh_stan, kWh_stan_god, f_kalib, ...
            detalji.max_kW, detalji.max_kW / broj_stanova);
end

% ====================================================================
function val = getparam(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end

% ====================================================================
function val = getfield_default(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
