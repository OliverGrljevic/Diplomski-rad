function [cijena_kupnja, cijena_prodaja, cij_detalji] = cijena_elektricne_energije(data, INV)
% CIJENA_ELEKTRICNE_ENERGIJE - Regulirani model cijena (Model Bijeli, RH)
%
% Implementira dvotarifni sustav za kucanstva u samoopskrbi prema vazecim
% HEP tarifama i otkupnim cijenama Ci od 01.11.2025., uz projekciju
% godisnjeg rasta razine tarife kroz period analize.
%
% Tarife:
%   VT (visoka tarifa) - radnim danom i subotom unutar dnevnog VT intervala
%   NT (niska tarifa)  - nocu, nedjeljom i state blagdanima cijeli dan
%
% Dnevni VT interval prati ljetno racunanje vremena:
%   ljetno  (od zadnje nedjelje u ozujku do zadnje nedjelje u listopadu): 08:00-21:59
%   zimsko                                                              : 07:00-20:59
%
% Cijena kupnje ukljucuje energiju, mrezarinu, naknadu za OIE i PDV.
% Cijena prodaje je fiksna otkupna cijena Ci (samoopskrba, Model Bijeli).
%
% ULAZI:
%   data : struct s poljem .time [N x 1] datetime
%   INV  : struct s tarifama i stopama rasta iz korisnicko_sucelje()
%
% IZLAZI:
%   cijena_kupnja  : [N x 1] cijena preuzimanja s mreze [EUR/kWh]
%   cijena_prodaja : [N x 1] otkupna cijena viska [EUR/kWh]
%   cij_detalji    : struct s maskom VT/NT i faktorima eskalacije

    if nargin < 2, INV = struct(); end

    %% --- PARAMETRI ---
    VT_kupnja = getparam(INV, 'VT_kupnja', 0.158500); % [EUR/kWh]
    NT_kupnja = getparam(INV, 'NT_kupnja', 0.084500); % [EUR/kWh]
    CiVT      = getparam(INV, 'CiVT',      0.077751); % [EUR/kWh]
    CiNT      = getparam(INV, 'CiNT',      0.038150); % [EUR/kWh]

    rast_kup = getparam(INV, 'rast_cijene_kupnja',  0.0);
    rast_pro = getparam(INV, 'rast_cijene_prodaja', 0.0);

    % Nedjelja i blagdani cijeli dan NT; subota prati dnevni VT/NT raspored.
    subota_NT = getparam(INV, 'subota_NT', false);

    t = data.time;
    N = numel(t);

    %% --- KALENDARSKE MASKE (vektorizirano) ---
    h   = hour(t);
    dow = weekday(t);          % 1 = nedjelja, 7 = subota

    je_nedjelja = (dow == 1);
    je_subota   = (dow == 7);
    je_blagdan  = blagdani_hr(t);

    % Cijeli dan NT
    cijeli_dan_NT = je_nedjelja | je_blagdan;
    if subota_NT
        cijeli_dan_NT = cijeli_dan_NT | je_subota;
    end

    % Ljetno racunanje vremena (tocno: zadnja nedjelja u ozujku / listopadu)
    je_ljetno = ljetno_vrijeme(t);

    % Dnevni VT interval
    unutar_VT = (je_ljetno  & h >= 8 & h < 22) | ...
                (~je_ljetno & h >= 7 & h < 21);

    je_VT = unutar_VT & ~cijeli_dan_NT;

    %% --- RAZINA TARIFE U PRVOJ GODINI ---
    cijena_kupnja  = NT_kupnja * ones(N, 1);
    cijena_prodaja = CiNT      * ones(N, 1);
    cijena_kupnja(je_VT)  = VT_kupnja;
    cijena_prodaja(je_VT) = CiVT;

    %% --- PROJEKCIJA RASTA KROZ PERIOD ANALIZE ---
    % Godina 1 zadrzava razinu cjenika; svaka sljedeca godina simulacije
    % skalira se odgovarajucom stopom rasta.
    god_idx = double(year(t) - year(t(1)));
    f_kup   = (1 + rast_kup).^god_idx;
    f_pro   = (1 + rast_pro).^god_idx;

    cijena_kupnja  = cijena_kupnja  .* f_kup;
    cijena_prodaja = cijena_prodaja .* f_pro;

    %% --- DETALJI ---
    cij_detalji.je_VT        = je_VT;
    cij_detalji.je_blagdan   = je_blagdan;
    cij_detalji.je_ljetno    = je_ljetno;
    cij_detalji.god_idx      = god_idx;
    cij_detalji.udio_VT      = mean(je_VT);
    cij_detalji.VT_kupnja    = VT_kupnja;
    cij_detalji.NT_kupnja    = NT_kupnja;
    cij_detalji.CiVT         = CiVT;
    cij_detalji.CiNT         = CiNT;
    cij_detalji.rast_kupnja  = rast_kup;
    cij_detalji.rast_prodaja = rast_pro;

    fprintf(['[Cijena] God.1: VT %.4f | NT %.4f | CiVT %.6f | CiNT %.6f EUR/kWh | ' ...
             'udio VT sati: %.1f %% | rast kupnja/prodaja: %.1f/%.1f %%/god\n'], ...
            VT_kupnja, NT_kupnja, CiVT, CiNT, 100*mean(je_VT), ...
            100*rast_kup, 100*rast_pro);
end

% ====================================================================
function maska = ljetno_vrijeme(t)
% Ljetno racunanje vremena: od zadnje nedjelje u ozujku do zadnje nedjelje
% u listopadu. Prijelaz se promatra na razini dana (satna rezolucija
% prijelaza u 02:00/03:00 nije bitna za energetsku bilancu).
    g_min = min(year(t));
    g_max = max(year(t));
    maska = false(numel(t), 1);
    dan_t = dateshift(t, 'start', 'day');

    for g = g_min:g_max
        poc = zadnja_nedjelja(g, 3);
        kra = zadnja_nedjelja(g, 10);
        maska = maska | (dan_t >= poc & dan_t < kra);
    end
end

% ====================================================================
function d = zadnja_nedjelja(godina, mjesec)
% Datum zadnje nedjelje u zadanom mjesecu.
    zadnji = datetime(godina, mjesec, eomday(godina, mjesec));
    d = zadnji - days(mod(weekday(zadnji) - 1, 7));
end

% ====================================================================
function maska = blagdani_hr(t)
% Neradni dani i drzavni praznici u Republici Hrvatskoj
% (Zakon o praznicima, spomendanima i neradnim danima u RH).
% Ukljuceni su nepomicni praznici te Uskrs, Uskrsni ponedjeljak i Tijelovo.
    dan_t = dateshift(t, 'start', 'day');
    g_min = min(year(t));
    g_max = max(year(t));

    % Nepomicni praznici: [mjesec dan]
    nepomicni = [ 1  1;   % Nova godina
                  1  6;   % Bogojavljenje (Sveta tri kralja)
                  5  1;   % Praznik rada
                  5 30;   % Dan drzavnosti
                  6 22;   % Dan antifasisticke borbe
                  8  5;   % Dan pobjede i domovinske zahvalnosti
                  8 15;   % Velika Gospa
                 11  1;   % Svi sveti
                 11 18;   % Dan sjecanja na zrtve Domovinskog rata
                 12 25;   % Bozic
                 12 26];  % Sveti Stjepan

    popis = datetime.empty(0, 1);
    for g = g_min:g_max
        popis = [popis; datetime(g, nepomicni(:,1), nepomicni(:,2))]; %#ok<AGROW>
        u = uskrs(g);
        popis = [popis; u; u + days(1); u + days(60)]; %#ok<AGROW>
        % u + 60 dana = Tijelovo (cetvrtak nakon Trojstva)
    end

    maska = ismember(dan_t, popis);
end

% ====================================================================
function d = uskrs(godina)
% Datum Uskrsa (gregorijanski kalendar), anonimni algoritam
% (Meeus / Jones / Butcher).
    a = mod(godina, 19);
    b = floor(godina / 100);
    c = mod(godina, 100);
    d1 = floor(b / 4);
    e = mod(b, 4);
    f = floor((b + 8) / 25);
    g = floor((b - f + 1) / 3);
    hh = mod(19*a + b - d1 - g + 15, 30);
    i = floor(c / 4);
    k = mod(c, 4);
    l = mod(32 + 2*e + 2*i - hh - k, 7);
    m = floor((a + 11*hh + 22*l) / 451);
    mjesec = floor((hh + l - 7*m + 114) / 31);
    dan    = mod(hh + l - 7*m + 114, 31) + 1;
    d = datetime(godina, mjesec, dan);
end

% ====================================================================
function val = getparam(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
