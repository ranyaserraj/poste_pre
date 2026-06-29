import { LightningElement, api, track } from 'lwc';
import getMissionHistory from '@salesforce/apex/HistoriquePhaseController.getMissionHistory';

export default class HistoriquePhase extends LightningElement {

    @api recordId;
    @api missionId;
    @api typePrestataire;

    @track _missionId   = null;
    @track allEvents    = [];
    @track isLoading    = true;
    @track activeFilter = 'Tous';

    _loadStarted = false;

    renderedCallback() {
        const id = this.missionId || this.recordId;
        if (id && id !== this._missionId && !this._loadStarted) {
            this._missionId   = id;
            this._loadStarted = true;
            this._loadHistory();
        }
    }

    async _loadHistory() {
        if (!this._missionId) { this.isLoading = false; return; }
        this.isLoading = true;
        try {
            const result = await getMissionHistory({ missionId: this._missionId });
            this.allEvents = (result || []).map(e => ({
                ...e,
                rowClass  : e.isDone    ? 'timeline-item item-done'
                          : e.isCurrent ? 'timeline-item item-current'
                          :               'timeline-item item-future',
                titleClass: e.isDone    ? 'event-title title-done'
                          : e.isCurrent ? 'event-title title-current'
                          :               'event-title title-future'
            }));
        } catch (e) {
            console.error('Erreur Historique:', e);
            this.allEvents = [];
        } finally {
            this.isLoading    = false;
            this._loadStarted = false;
        }
    }

    get titre() {
        return this.typePrestataire === 'Avocat'
            ? 'Historique de Phase'
            : 'Historique de la mission';
    }

    get sousTitre() {
        return this.typePrestataire === 'Avocat'
            ? 'Chronologie complète des phases'
            : 'Chronologie complète toutes phases';
    }

    get filters() {
        return ['Tous', 'Création / Phases', 'Documents', 'Honoraires', 'Statuts', 'Instructions']
            .map(name => ({
                name,
                class: name === this.activeFilter ? 'filter-btn active' : 'filter-btn'
            }));
    }

    get filteredEvents() {
        if (!this.allEvents || !this.allEvents.length) return [];
        if (this.activeFilter === 'Tous') return this.allEvents;
        return this.allEvents.filter(e => e.category === this.activeFilter);
    }

    get hasEvents() { return this.filteredEvents.length > 0; }

    handleFilterClick(event) { this.activeFilter = event.target.dataset.name; }
    handleClose()             { this.dispatchEvent(new CustomEvent('close')); }
}