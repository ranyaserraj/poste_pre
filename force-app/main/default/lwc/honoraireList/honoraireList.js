import { LightningElement, api, wire, track } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import getHonorairesByMission from '@salesforce/apex/HonoraireController.getHonorairesByMission';

const STATUT_COLORS = {
    'Soumis'       : { bg: '#e8f0fe', text: '#1a56db' },
    'En validation': { bg: '#fff3cd', text: '#856404' },
    'Validé'       : { bg: '#d4edda', text: '#155724' },
    'Rejeté'       : { bg: '#f8d7da', text: '#721c24' },
    'Annulé'       : { bg: '#e2e3e5', text: '#383d41' },
    'Nouvelle'     : { bg: '#e8f0fe', text: '#1a56db' },
};

function fmtDate(val) {
    if (!val) return '—';
    const d = new Date(val);
    return d.toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit', year: 'numeric' });
}

function fmtMontant(val) {
    if (val == null) return '—';
    return new Intl.NumberFormat('fr-MA', { style: 'currency', currency: 'MAD' }).format(val);
}

export default class HonoraireList extends LightningElement {

    @api missionId;

    @track _wiredResult;
    @track honoraires = [];
    @track showModal = false;
    @track selectedHonoraireId = null;
    @track isReadOnly = false;

    @wire(getHonorairesByMission, { missionId: '$missionId' })
    wiredHonoraires(result) {
        this._wiredResult = result;
        if (result.data) {
            this.honoraires = result.data.map(h => {
                const colors = STATUT_COLORS[h.Statut__c] || { bg: '#e2e3e5', text: '#383d41' };
                return {
                    ...h,
                    dateFmt   : fmtDate(h.Date_de_la_note__c),
                    montantFmt: fmtMontant(h.Montant_HT__c),
                    statutStyle: `background:${colors.bg};color:${colors.text};padding:2px 8px;border-radius:12px;font-size:12px;font-weight:600;`,
                };
            });
        }
    }

    get hasHonoraires() { return this.honoraires.length > 0; }
    get modalTitle() { return this.isReadOnly ? 'Détail note d\'honoraires' : 'Nouvelle note d\'honoraires'; }

    handleAdd() {
        this.selectedHonoraireId = null;
        this.showModal = true;
    }

    handleRowClick(evt) {
        this.selectedHonoraireId = evt.currentTarget.dataset.id;
        this.showModal = true;
    }

    handleClose() {
        this.showModal = false;
        this.selectedHonoraireId = null;
    }

    handleOverlayClick() { this.handleClose(); }
    stopProp(evt) { evt.stopPropagation(); }

    async handleSaved() {
        this.showModal = false;
        this.selectedHonoraireId = null;
        await refreshApex(this._wiredResult);
    }
}