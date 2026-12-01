function data = prosiri_meteo(data, n_god_cilj, tiho)
% PROSIRI_METEO - Ciklicki nastavak meteoroloskog niza do zadanog broja
% kalendarskih godina.
%
% Preslikavanje se radi po kalendarskom kljucu (mjesec, dan, sat), a ne po
% poziciji u nizu, pa prijestupne godine ne uzrokuju pomak godisnjeg doba.
% Dan 29. veljace preuzima vrijednosti 28. veljace kada izvorna godina nije
% prijestupna. Izvorna godina bira se ciklicki, cime se cuva varijabilnost
% medju godinama.
%
% ULAZI:
%   data       : struct s poljima .time, .Gi, .T, .V, .n_godina
%   n_god_cilj : zeljeni broj kalendarskih godina
%   tiho       : (opcionalno) true potiskuje ispis
%
% IZLAZ:
%   data : prosirena struktura (.n_godina = n_god_cilj, .prosiren = true)

    if nargin < 3, tiho = false; end

    % Ako je raspolozivi niz dulji od perioda analize, visak se odbacuje
    % kako bi se godine simulacije i godine financijske projekcije
    % poklapale. Time model podnosi niz proizvoljne duljine.
    if n_god_cilj < data.n_godina
        g_prva  = year(data.time(1));
        zadrzi  = year(data.time) < g_prva + n_god_cilj;
        data.time = data.time(zadrzi);
        data.Gi   = data.Gi(zadrzi);
        data.T    = data.T(zadrzi);
        data.V    = data.V(zadrzi);
        if ~tiho
            fprintf(['[PripremaMeteo] Niz skracen s %d na %d godina ' ...
                     '(period analize je kraci od raspolozivih podataka).\n'], ...
                    data.n_godina, n_god_cilj);
        end
        data.n_godina      = n_god_cilj;
        data.godina_raspon = sprintf('%d-%d', g_prva, g_prva + n_god_cilj - 1);
        return
    end

    if n_god_cilj == data.n_godina
        return
    end

    t_orig   = data.time;
    god_orig = data.n_godina;
    g_izvor  = unique(year(t_orig))';
    g_prva   = year(t_orig(1));
    g_zadnja = g_prva + n_god_cilj - 1;

    kljuc  = @(t) month(t)*10000 + day(t)*100 + hour(t);
    k_orig = kljuc(t_orig);
    god_o  = year(t_orig);

    min_t = minute(t_orig(1));
    sek_t = second(t_orig(1));

    % Predalokacija (gornja granica: sve godine prijestupne)
    n_dod_max = (n_god_cilj - god_orig) * 8784;
    t_dod  = NaT(n_dod_max, 1);
    Gi_dod = zeros(n_dod_max, 1);
    T_dod  = zeros(n_dod_max, 1);
    V_dod  = zeros(n_dod_max, 1);
    poz    = 0;

    for g = (g_prva + god_orig) : g_zadnja
        g_s     = g_izvor(mod(g - g_prva - god_orig, god_orig) + 1);
        maska_s = (god_o == g_s);
        idx_s   = find(maska_s);
        k_s     = k_orig(maska_s);

        t_cilj = (datetime(g,1,1,0,min_t,sek_t) : hours(1) : ...
                  datetime(g,12,31,23,min_t,sek_t))';
        k_c = kljuc(t_cilj);

        [ima, loc] = ismember(k_c, k_s);
        if any(~ima)
            % 29. veljace -> 28. veljace istoga sata
            k_zam = 2*10000 + 28*100 + hour(t_cilj(~ima));
            [~, loc2] = ismember(k_zam, k_s);
            loc(~ima) = loc2;
        end

        izvor = idx_s(loc);
        n_c   = numel(t_cilj);
        t_dod(poz+1:poz+n_c)  = t_cilj;
        Gi_dod(poz+1:poz+n_c) = data.Gi(izvor);
        T_dod(poz+1:poz+n_c)  = data.T(izvor);
        V_dod(poz+1:poz+n_c)  = data.V(izvor);
        poz = poz + n_c;
    end

    data.time     = [t_orig;  t_dod(1:poz)];
    data.Gi       = [data.Gi; Gi_dod(1:poz)];
    data.T        = [data.T;  T_dod(1:poz)];
    data.V        = [data.V;  V_dod(1:poz)];
    data.n_godina = n_god_cilj;
    data.prosiren = true;

    if ~tiho
        fprintf(['[PripremaMeteo] Niz prosiren s %d na %d godina ' ...
                 '(ciklicki, po kalendarskom kljucu). Ukupno %d sati.\n'], ...
                god_orig, n_god_cilj, numel(data.time));
    end
end
