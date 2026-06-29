/*import { LightningElement, track } from 'lwc';
import getPrestataireType from '@salesforce/apex/AvocatKpiController.getPrestataireType';
import getAvocatKpis      from '@salesforce/apex/AvocatKpiController.getAvocatKpis';

export default class PrestataireHome extends LightningElement {

    @track prestataireType = null;
    @track kpis            = null;
    isLoading = true;
    hasError  = false;

    connectedCallback() {
        this._load();
    }

    async _load() {
        try {
            this.prestataireType = await getPrestataireType();

            if ((this.prestataireType || '').toLowerCase() === 'avocat') {
                this.kpis = await getAvocatKpis();
            }

            this.isLoading = false;
        } catch (e) {
            console.error('Erreur prestataireHome:', e);
            this.hasError  = true;
            this.isLoading = false;
        }
    }

    get isAvocat() {
        return (this.prestataireType || '').toLowerCase() === 'avocat';
    }

    get isOtherProfile() {
        return !this.isLoading && !this.hasError && !this.isAvocat;
    }

    // Missions
    get missionsInitiees()      { return this.kpis?.missionsInitiees ?? 0; }
    get missionsPrisesEnCharge() { return this.kpis?.missionsPrisesEnCharge ?? 0; }
    get missionsEnCours()        { return this.kpis?.missionsEnCours ?? 0; }
    get missionsRejetees()       { return this.kpis?.missionsRejetees ?? 0; }
    get missionsCloturees()      { return this.kpis?.missionsCloturees ?? 0; }

    // Phases
    get phasesPremiereInstance() { return this.kpis?.phasesPremiereInstance ?? 0; }
    get phasesCourAppel()        { return this.kpis?.phasesCourAppel ?? 0; }
    get phasesCourCassation()    { return this.kpis?.phasesCourCassation ?? 0; }
}*/

/**
 * prestataireHome.js
 * ─────────────────────────────────────────────────────────────────
 * Composant LWC principal du portail prestataire.
 * Gère le routage vers le bon tableau de bord selon le profil
 * (Avocat, Médecin, Expert RD…).
 *
 * Architecture réelle :
 *   - Poste Gestionnaire  →  AS400
 *   - GED                 →  Alfresco (alfrescoId)
 *   - SF                  →  CRM + Experience Cloud
 *
 * Profils supportés :
 *   'avocat'    → KPIs juridiques (phases, plaidoiries)
 *   'expert rd' → KPIs évaluation RD (Dintilhac, protocoles, GED Alfresco)
 *   autres      → message "profil non configuré"
 * ─────────────────────────────────────────────────────────────────
 */
import { LightningElement, track } from 'lwc';
import basePath from '@salesforce/community/basePath';
import { navigateToMissionsListWithStatutFilter } from 'c/missionUrlUtils';
import getPrestataireType from '@salesforce/apex/AvocatKpiController.getPrestataireType';
import getAvocatKpis      from '@salesforce/apex/AvocatKpiController.getAvocatKpis';
import getExpertRdKpis    from '@salesforce/apex/ExpertRdKpiController.getExpertRdKpis';
import getMissionKpis     from '@salesforce/apex/MissionPortailController7.getMissionKpis';
import getMedecinKpis     from '@salesforce/apex/MissionPortailController7.getMedecinKpis';

export default class PrestataireHome extends LightningElement {

    @track prestataireType = null;
    @track kpis            = null;
    isLoading = true;
    hasError  = false;

    connectedCallback() {
        this._load();
    }

    _profilKey() {
        return (this.prestataireType || '').trim().toLowerCase();
    }

    async _load() {
        try {
            this.prestataireType = await getPrestataireType();
        } catch (e) {
            console.error('Erreur prestataireHome (profil):', e);
            this.hasError  = true;
            this.isLoading = false;
            return;
        }

        try {
            const profil = this._profilKey();

            if (profil === 'avocat') {
                this.kpis = await getAvocatKpis();
            } else if (profil === 'expert_rd') {
                this.kpis = await getExpertRdKpis();
            } else if (profil === 'clinique') {
                this.kpis = await getMissionKpis();
            } else if (profil === 'medecin' || profil.includes('medecin')) {
                this.kpis = await getMedecinKpis();
            }
        } catch (e) {
            console.error('Erreur prestataireHome (KPIs):', e);
        }

        this.isLoading = false;
    }

    // -- Routage profil --
    get isAvocat()   { return this._profilKey() === 'avocat'; }
    get isExpertRd() { return this._profilKey() === 'expert_rd'; }
    get isClinique() { return this._profilKey() === 'clinique'; }
    get isMedecin()  {
        const p = this._profilKey();
        return p === 'medecin' || p.includes('medecin');
    }
    get isOtherProfile() {
        return !this.isLoading && !this.hasError
            && !this.isAvocat && !this.isExpertRd && !this.isClinique && !this.isMedecin;
    }

    // -- KPIs Clinique : missions --
    get clinInitiees()     { return this.kpis?.initiees     ?? 0; }
    get clinPecEnAttente() { return this.kpis?.pecEnAttente ?? 0; }
    get clinPecAccordees() { return this.kpis?.pecAccordees ?? 0; }
    get clinComplement()   { return this.kpis?.complement   ?? 0; }
    get clinPecRejetees()  { return this.kpis?.pecRejetees  ?? 0; }
    get clinEnCours()      { return this.kpis?.enCours      ?? 0; }
    get clinCloturees()    { return this.kpis?.cloturees    ?? 0; }

    // -- KPIs Avocat --
    get missionsInitiees()       { return this.kpis?.missionsInitiees       ?? 0; }
    get missionsPrisesEnCharge() { return this.kpis?.missionsPrisesEnCharge ?? 0; }
    get missionsEnCours()        { return this.kpis?.missionsEnCours        ?? 0; }
    get missionsRejetees()       { return this.kpis?.missionsRejetees       ?? 0; }
    get missionsCloturees()      { return this.kpis?.missionsCloturees      ?? 0; }
    get phasesPremiereInstance() { return this.kpis?.phasesPremiereInstance ?? 0; }
    get phasesCourAppel()        { return this.kpis?.phasesCourAppel        ?? 0; }
    get phasesCourCassation()    { return this.kpis?.phasesCourCassation    ?? 0; }

    // -- KPIs Expert RD --
    get rdMissionsInitiees()       { return this.kpis?.missionsInitiees       ?? 0; }
    get rdMissionsPrisesEnCharge() { return this.kpis?.missionsPrisesEnCharge ?? 0; }
    get rdExpertisesEnCours()      { return this.kpis?.expertisesEnCours      ?? 0; }
    get rdRapportsEnvoyes()        { return this.kpis?.rapportsEnvoyes        ?? 0; }
    get rdRapportsValides()        { return this.kpis?.rapportsValides        ?? 0; }
    get rdMissionsRejetees()       { return this.kpis?.missionsRejetees       ?? 0; }
    get rdMissionsCloturees()      { return this.kpis?.missionsCloturees      ?? 0; }

    // -- KPIs Médecin --
    get medInitiees()       { return this.kpis?.missionsInitiees       ?? 0; }
    get medPrisesEnCharge() { return this.kpis?.missionsPrisesEnCharge ?? 0; }
    get medEnCours()        { return this.kpis?.missionsEnCours        ?? 0; }
    get medRapportsEnvoyes(){ return this.kpis?.rapportsEnvoyes        ?? 0; }
    get medRejetees()       { return this.kpis?.missionsRejetees       ?? 0; }
    get medCloturees()      { return this.kpis?.missionsCloturees      ?? 0; }

    handleMedKpiClick(event) {
        const statut = event.currentTarget.dataset.statut;
        if (statut) {
            navigateToMissionsListWithStatutFilter(statut, basePath);
        }
    }

    handleMedKpiKeydown(event) {
        if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            this.handleMedKpiClick(event);
        }
    }
}