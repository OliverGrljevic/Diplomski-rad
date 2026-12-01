function [P_bat_zahtjev, ems_detalji] = ems(P_pv_kW, P_pot_kW, cijena_kupnja, ...
                                           cijena_prodaja, time, EMS)
% EMS - Energetski upravljacki sustav temeljen na pravilima
%
% Odredjuje satni zahtjev snage prema bateriji na temelju viska ili manjka
% PV energije i odnosa kupovne i otkupne cijene.
%
% Osnova odluke je ekonomska usporedba dvaju nacina uporabe jednog kWh
% viska PV energije:
%
%   (a) prodaja u mrezu            -> prihod  c_prodaja(i)
%   (b) pohrana i kasnija uporaba  -> izbjegnuta kupnja  eta_rt * c_kup,max(dan)
%
% Pohrana se preferira kada je (b) > (a). Analogno, baterija se prazni
% samo u satima u kojima je kupovna cijena iznad dnevne srednje razine,
% jer se energija inace isplati sacuvati za skuplje sate istoga dana.
%
% Rasporedi dvotarifnog sustava poznati su unaprijed (objavljeni cjenik),
% pa koristenje dnevnih ekstrema kupovne cijene ne predstavlja
% pretpostavku o prognozi, nego poznatu determinističku informaciju.
%
% ULAZI:
%   P_pv_kW        : [N x 1] AC snaga PV sustava [kW]
%   P_pot_kW       : [N x 1] snaga potrosnje [kW]
%   cijena_kupnja  : [N x 1] kupovna cijena [EUR/kWh]
%   cijena_prodaja : [N x 1] otkupna cijena [EUR/kWh]
%   time           : [N x 1] datetime vektor
%   EMS            : struct parametara iz korisnicko_sucelje()
%
% IZLAZI:
%   P_bat_zahtjev : [N x 1] zahtjev snage prema bateriji [kW]
%                   (+ punjenje, - praznjenje)
%   ems_detalji   : struct s maskama odluka i pragovima

    P_pv_kW  = P_pv_kW(:);
    P_pot_kW = P_pot_kW(:);
    cijena_kupnja  = cijena_kupnja(:);
    cijena_prodaja = cijena_prodaja(:);
    N = numel(P_pv_kW);

    eta_rt      = getparam(EMS, 'eta_rt_ocekivani', 0.92);
    auto_prag   = getparam(EMS, 'auto_pragovi', true);
    udio_poh    = getparam(EMS, 'udio_pohrana_visak', 1.00);
    udio_vrh    = getparam(EMS, 'udio_bat_vrh', 1.00);
    udio_ostalo = getparam(EMS, 'udio_bat_ostalo', 0.00);

    P_neto = P_pv_kW - P_pot_kW;      % + visak, - manjak

    %% --- DNEVNI EKSTREMI KUPOVNE CIJENE ---
    % Grupiranje po kalendarskom danu; koristi se za skalu odluke, pa je
    % pravilo neosjetljivo na razinu cijene (i na njezin rast kroz godine).
    [~, ~, dan_id] = unique(dateshift(time(:), 'start', 'day'));
    c_kup_max_dan = accumarray(dan_id, cijena_kupnja, [], @max);
    c_kup_min_dan = accumarray(dan_id, cijena_kupnja, [], @min);
    c_max = c_kup_max_dan(dan_id);
    c_min = c_kup_min_dan(dan_id);

    %% --- PRAGOVI ODLUKE ---
    if auto_prag
        % Pohrana: vrijednost pohranjenog kWh u odnosu na otkupnu cijenu
        vrijednost_pohrane = eta_rt * c_max;
        pohrani_sve = vrijednost_pohrane > cijena_prodaja;
        % Praznjenje: kupovna cijena iznad dnevne srednje razine
        prag_praz = 0.5 * (c_min + c_max);
        je_skupo  = cijena_kupnja >= prag_praz;
    else
        prag_poh  = getparam(EMS, 'prag_pohrana_EUR',    0.09);
        prag_praz = getparam(EMS, 'prag_praznjenje_EUR', 0.11) * ones(N, 1);
        pohrani_sve = cijena_prodaja < prag_poh;
        je_skupo    = cijena_kupnja > prag_praz;
        vrijednost_pohrane = eta_rt * c_max;
    end

    %% --- ZAHTJEV PREMA BATERIJI ---
    P_bat_zahtjev = zeros(N, 1);

    % Visak PV energije -> punjenje
    m_visak = P_neto > 0;
    udio_v  = zeros(N, 1);
    udio_v(m_visak &  pohrani_sve) = udio_poh;
    udio_v(m_visak & ~pohrani_sve) = 0;
    P_bat_zahtjev(m_visak) = P_neto(m_visak) .* udio_v(m_visak);

    % Manjak energije -> praznjenje
    m_manjak = P_neto < 0;
    udio_m   = zeros(N, 1);
    udio_m(m_manjak &  je_skupo) = udio_vrh;
    udio_m(m_manjak & ~je_skupo) = udio_ostalo;
    P_bat_zahtjev(m_manjak) = P_neto(m_manjak) .* udio_m(m_manjak);

    %% --- DETALJI ---
    ems_detalji.P_neto             = P_neto;
    ems_detalji.pohrani_sve        = pohrani_sve;
    ems_detalji.je_skupo           = je_skupo;
    ems_detalji.prag_praznjenje    = prag_praz;
    ems_detalji.vrijednost_pohrane = vrijednost_pohrane;
    ems_detalji.auto_pragovi       = auto_prag;
    ems_detalji.udio_sati_pohrane  = mean(m_visak & pohrani_sve);
    ems_detalji.udio_sati_prodaje  = mean(m_visak & ~pohrani_sve);

    fprintf(['[EMS] nacin: %s | sati s viskom: %.1f %% (pohrana %.1f %%, prodaja %.1f %%) | ' ...
             'sati s manjkom: %.1f %% (skupi %.1f %%)\n'], ...
            ternarni(auto_prag, 'ekonomski test', 'fiksni pragovi'), ...
            100*mean(m_visak), 100*mean(m_visak & pohrani_sve), ...
            100*mean(m_visak & ~pohrani_sve), ...
            100*mean(m_manjak), 100*mean(m_manjak & je_skupo));
end

% ====================================================================
function s = ternarni(uvjet, a, b)
    if uvjet, s = a; else, s = b; end
end

% ====================================================================
function val = getparam(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
