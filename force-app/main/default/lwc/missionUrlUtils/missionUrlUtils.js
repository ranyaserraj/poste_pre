/**
 * Paramètre canonique Experience Cloud pour l’@api missionId des fiches mission.
 * Ne pas dupliquer missionId + c__missionId dans l’URL.
 */
export const CANONICAL_MISSION_URL_PARAM = 'c__missionId';
export const MISSION_STATUT_FILTER_STORAGE_KEY = 'missionPortail_statutFilter';

const LEGACY_URL_PARAMS = ['missionId', 'c__recordId', 'recordId'];

export function buildMissionDetailQueryString(missionId) {
  if (!missionId) {
    return '';
  }
  return `${CANONICAL_MISSION_URL_PARAM}=${encodeURIComponent(missionId)}`;
}

/**
 * Garde uniquement c__missionId dans la barre d’adresse (supprime missionId, etc.).
 */
export function canonicalizeMissionUrl(missionId) {
  if (typeof window === 'undefined' || !missionId) {
    return;
  }
  try {
    const url = new URL(window.location.href);
    let changed = false;
    if (url.searchParams.get(CANONICAL_MISSION_URL_PARAM) !== missionId) {
      url.searchParams.set(CANONICAL_MISSION_URL_PARAM, missionId);
      changed = true;
    }
    for (let i = 0; i < LEGACY_URL_PARAMS.length; i++) {
      const key = LEGACY_URL_PARAMS[i];
      if (url.searchParams.has(key)) {
        url.searchParams.delete(key);
        changed = true;
      }
    }
    if (changed) {
      window.history.replaceState({}, '', url.toString());
    }
  } catch (e) {
    /* LWR / restrictions navigateur */
  }
}

function communityPathUpToS() {
  const path = window.location.pathname || '';
  const idx = path.indexOf('/s/');
  if (idx === -1) {
    return '';
  }
  return path.slice(0, idx + 2);
}

function pathnameSiteRootPrefix() {
  const path = (window.location.pathname || '').replace(/\/+$/, '');
  const segs = path.split('/').filter(Boolean);
  if (!segs.length) {
    return '';
  }
  return `/${segs[0]}`;
}

function normalizeCommunityBasePath(raw) {
  let p = typeof raw === 'string' ? raw.trim().replace(/\/+$/, '') : '';
  if (!p) {
    return '';
  }
  if (!p.startsWith('/')) {
    p = `/${p}`;
  }
  const path = window.location.pathname || '';
  const siteUsesS = path.includes('/s/');
  if (!siteUsesS) {
    p = p.replace(/\/s$/i, '');
  } else if (!/\/s$/i.test(p)) {
    p = `${p}/s`;
  }
  return p.replace(/\/{2,}/g, '/');
}

/**
 * Redirection vers une page détail mission Experience Cloud (même logique que missionPortail).
 * @param {string} missionId
 * @param {string} [urlSlug='missionmedecin']
 * @param {string} [communityBasePath] — @salesforce/community/basePath
 * @returns {boolean} true si la navigation a été déclenchée
 */
export function navigateToExperienceMissionDetail(
  missionId,
  urlSlug = 'missionmedecin',
  communityBasePath = ''
) {
  if (!missionId || typeof window === 'undefined') {
    return false;
  }

  const slug = (urlSlug || 'mission-detail').replace(/^\/+/, '');
  const q = buildMissionDetailQueryString(missionId);
  const pathSeg = encodeURIComponent(slug);
  const origin = window.location.origin;

  let bp = normalizeCommunityBasePath(communityBasePath);
  if (!bp) {
    bp = pathnameSiteRootPrefix();
  }
  if (bp) {
    window.location.assign(`${origin}${bp}/${pathSeg}?${q}`);
    return true;
  }

  const legacy = communityPathUpToS();
  if (legacy) {
    window.location.assign(`${origin}${legacy}/${pathSeg}?${q}`);
    return true;
  }

  return false;
}

/** Mémorise le filtre statut avant navigation vers la liste (URL inchangée). */
export function setPendingStatutFilter(statut) {
  if (typeof window === 'undefined' || !statut || statut === 'toutes') {
    return;
  }
  try {
    sessionStorage.setItem(MISSION_STATUT_FILTER_STORAGE_KEY, statut);
  } catch (e) {
    /* navigateur / mode privé */
  }
}

/** Lit et efface le filtre statut mémorisé (une seule application au chargement). */
export function consumePendingStatutFilter() {
  if (typeof window === 'undefined') {
    return null;
  }
  try {
    const statut = sessionStorage.getItem(MISSION_STATUT_FILTER_STORAGE_KEY);
    if (statut) {
      sessionStorage.removeItem(MISSION_STATUT_FILTER_STORAGE_KEY);
    }
    return statut || null;
  } catch (e) {
    return null;
  }
}

/** URL relative de la page liste missions (même logique que portalNavigation). */
export function buildMissionsListUrl(communityBasePath = '') {
  const root = (communityBasePath || '').replace(/\/+$/, '');
  return root ? `${root}/` : '/';
}

/** Redirection vers /PP/ avec filtre statut appliqué via sessionStorage (pas d’URL). */
export function navigateToMissionsListWithStatutFilter(statut, communityBasePath = '') {
  if (typeof window === 'undefined') {
    return false;
  }
  setPendingStatutFilter(statut);
  window.location.href = buildMissionsListUrl(communityBasePath);
  return true;
}
