function data = priprema_meteo_podataka(filename)
% PRIPREMA_METEO_PODATAKA - Ucitava i obraduje PVGIS CSV podatke o suncevom zracenju
%
% Datoteka se moze zadati kao argument. Ako se ne zada, trazi se bilo koja
% datoteka oblika Timeseries_*.csv u radnoj mapi, pa korisnik moze jednostavno
% zamijeniti ulazni niz drugom lokacijom ili drugim rasponom godina.
%
% Ulaz:
%   filename : (opcionalno) naziv CSV datoteke preuzete s PVGIS-a
%
% Izlaz - struct 'data':
%   .time          : [N×1] datetime
%   .Gi            : [N×1] iradijancija u ravnini panela G(i) [W/m²]
%   .T             : [N×1] temperatura zraka na 2 m visine [°C]
%   .V             : [N×1] brzina vjetra na 10 m visine [m/s]
%   .godina_raspon : raspon godina u podacima, npr. '2005-2023'
%   .n_godina      : broj cijelih kalendarskih godina u skupu podataka

    if nargin < 1 || isempty(filename)
        kand = dir('Timeseries_*.csv');
        if isempty(kand)
            error(['[PripremaMeteo] U radnoj mapi nema datoteke oblika ' ...
                   'Timeseries_*.csv. Zadajte naziv datoteke kao argument.']);
        end
        filename = kand(1).name;
        if numel(kand) > 1
            fprintf(['[PripremaMeteo] Pronadeno %d datoteka; koristi se %s. ' ...
                     'Za drugu zadajte naziv kao argument.\n'], numel(kand), filename);
        end
    end

    %% --- 1. UCITAJ CSV ---
    try
        raw = readtable(filename, 'CommentStyle', '#', 'VariableNamingRule', 'modify');
    catch ME
        error('[PripremaMeteo] Ne mogu ucitati datoteku %s: %s', filename, ME.message);
    end
    vars = raw.Properties.VariableNames;
    data.datoteka = filename;

    %% --- 2. PARSIRANJE STUPACA ---
    % Vrijeme
    time_col = vars{contains(lower(vars), 'time')};
    try
        time_raw = datetime(raw.(time_col), 'InputFormat', 'yyyyMMdd:HHmm');
    catch
        try
            time_raw = datetime(raw.(time_col));
        catch
            error('[PripremaMeteo] Ne mogu parsirati stupac vremena: %s', time_col);
        end
    end

    % G(i) - traži stupac koji sadrži 'G' i 'i' (POA iradijancija u ravnini panela)
    Gi_raw = [];
    for i = 1:length(vars)
        if contains(vars{i},'G') && contains(vars{i},'i')
            Gi_raw = double(raw.(vars{i}));
            break
        end
    end
    if isempty(Gi_raw), error('[PripremaMeteo] G(i) stupac nije pronađen.'); end

    % Temperatura T2m
    T_raw = [];
    for i = 1:length(vars)
        if contains(vars{i},'T2m')
            T_raw = double(raw.(vars{i}));
            break
        end
    end
    if isempty(T_raw), error('[PripremaMeteo] T2m stupac nije pronađen.'); end

    % Vjetar WS10m
    V_raw = [];
    for i = 1:length(vars)
        if contains(vars{i},'WS10m')
            V_raw = double(raw.(vars{i}));
            break
        end
    end
    if isempty(V_raw), error('[PripremaMeteo] WS10m stupac nije pronađen.'); end

    %% --- 3. VALIDACIJA I ČIŠĆENJE ---
    % Ukloni NaT/NaN
    valid = ~isnat(time_raw) & ~isnan(Gi_raw) & ~isnan(T_raw) & ~isnan(V_raw);

    % Fizikalna ograničenja (outlier removal)
    valid = valid & Gi_raw >= 0    & Gi_raw <= 1400;  % max ekstraterest. ~1361 W/m²
    % za sad nisam siguran zelim li ovo izbaciti obzirom da su i ti
    % ekstremi moguci
    %valid = valid & T_raw   >= -40  & T_raw   <= 60;    % realni raspon za Zagreb
    %valid = valid & V_raw   >= 0    & V_raw   <= 50;    % max vjetar

    n_izbaceno = sum(~valid);
    if n_izbaceno > 0
        fprintf('[PripremaMeteo] Izbačeno %d nevažećih redaka.\n', n_izbaceno);
    end

    time_raw = time_raw(valid);
    Gi_raw  = Gi_raw(valid);
    T_raw    = T_raw(valid);
    V_raw    = V_raw(valid);

    %% --- 4. ZADRZI SAMO CIJELE KALENDARSKE GODINE ---
    % Godisnji prosjeci i tarifni obracun imaju smisla samo nad cijelim
    % kalendarskim godinama, pa se nepotpune godine na pocetku i na kraju
    % niza odbacuju. Time model podnosi bilo koji raspon podataka preuzet
    % s PVGIS-a, a ne samo cijele godine.
    god_vec   = year(time_raw);
    godine    = unique(god_vec)';
    sati_god  = arrayfun(@(g) sum(god_vec == g), godine);
    ocekivano = 8760 + 24*(mod(godine,4)==0 & (mod(godine,100)~=0 | mod(godine,400)==0));
    potpune   = godine(sati_god >= 0.995*ocekivano);

    if isempty(potpune)
        error(['[PripremaMeteo] U datoteci nema nijedne cijele kalendarske ' ...
               'godine. Preuzmite niz koji obuhvaca barem jednu punu godinu.']);
    end
    if numel(potpune) < numel(godine)
        odbacene = setdiff(godine, potpune);
        fprintf(['[PripremaMeteo] Odbacene nepotpune godine: %s ' ...
                 '(zadrzano %d cijelih godina).\n'], ...
                strjoin(compose('%d', odbacene), ', '), numel(potpune));
    end

    maska_god = ismember(god_vec, potpune);
    time_raw  = time_raw(maska_god);
    Gi_raw    = Gi_raw(maska_god);
    T_raw     = T_raw(maska_god);
    V_raw     = V_raw(maska_god);

    godine_ok = potpune;
    n_godina  = numel(godine_ok);

    %% --- 5. IZLAZNI NIZOVI ---
    % Podaci su u CSV-u kronoloski uredjeni, pa dodatno grupiranje po
    % godinama nije potrebno. Negativne vrijednosti iradijancije (numericki
    % artefakti baze) postavljaju se na nulu.
    t_sve  = time_raw;
    Gi_sve = max(0, Gi_raw);
    T_sve  = T_raw;
    V_sve  = V_raw;

    %% --- 6. PAKIRANJE IZLAZA ---
    data.time          = t_sve;
    data.Gi            = Gi_sve;
    data.T             = T_sve;
    data.V             = V_sve;
    data.godina_raspon = sprintf('%d-%d', min(godine_ok), max(godine_ok));
    data.n_godina      = n_godina;

    fprintf('[PripremaMeteo] Učitano %d sati (%d godina). Prosječna godišnja iradijancija: %.0f kWh/m²\n', ...
            length(Gi_sve), n_godina, sum(Gi_sve)/n_godina/1000);
end
