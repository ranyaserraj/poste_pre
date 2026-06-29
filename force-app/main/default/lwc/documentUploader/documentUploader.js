import { LightningElement, api, wire, track } from 'lwc';
import { refreshApex }             from '@salesforce/apex';
import getDocumentsParametrage     from '@salesforce/apex/DocumentController.getDocumentsParametrage';
import getDocumentsMission         from '@salesforce/apex/DocumentController.getDocumentsMission';
import createDocument              from '@salesforce/apex/DocumentController.createDocument';
import uploadToGED                 from '@salesforce/apex/DocumentController.uploadToGED';
import getDocumentContent          from '@salesforce/apex/DocumentController.getDocumentContent';

/* ── Utilitaires ── */
const EXT_MAP = {
    pdf  : { icon: 'doctype:pdf',   cls: 'pdf'  },
    jpg  : { icon: 'doctype:image', cls: 'img'  },
    jpeg : { icon: 'doctype:image', cls: 'img'  },
    png  : { icon: 'doctype:image', cls: 'img'  },
    gif  : { icon: 'doctype:image', cls: 'img'  },
    xls  : { icon: 'doctype:excel', cls: 'xls'  },
    xlsx : { icon: 'doctype:excel', cls: 'xls'  },
    doc  : { icon: 'doctype:word',  cls: 'word' },
    docx : { icon: 'doctype:word',  cls: 'word' },
    zip  : { icon: 'doctype:zip',   cls: 'zip'  },
};

function extInfo(filename) {
    const ext = (filename || '').split('.').pop().toLowerCase();
    return EXT_MAP[ext] || { icon: 'doctype:unknown', cls: 'other' };
}

function fmtDate(val) {
    if (!val) return '—';
    const d = new Date(val);
    return d.toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit', year: 'numeric' });
}

function toBase64(file) {
    return new Promise((res, rej) => {
        const r = new FileReader();
        r.onload  = () => res(r.result.split(',')[1]);
        r.onerror = () => rej(new Error('Lecture fichier échouée'));
        r.readAsDataURL(file);
    });
}

const MAX_FILES = 10;
let UID = 0;
function uid() { return String(++UID); }

export default class DocumentUploader extends LightningElement {

    @api recordId;

    /* ── Données ── */
    @track _parametrage   = [];
    @track _docsMission   = [];
    @track _isLoading     = true;
    _wiredDocsResult;

    /* ── Sélection ── */
    @track _selectedId    = null;

    /* ── Queue fichiers ── */
    @track _pendingFiles  = [];
    @track _isSending     = false;
    @track _errorMsg      = '';
    @track _isDragOn      = false;

    /* ── Modal ── */
    @track showModal      = false;
    @track modalTitle     = '';
    @track modalUrl       = '';
    @track modalIsPdf     = false;
    @track modalIsLoading = false;

    /* ═══ CYCLE DE VIE ═══
     * On utilise connectedCallback + appel impératif pour éviter
     * le problème du wire qui se déclenche avec recordId = undefined
     * quand le composant est monté depuis un parent qui résout l'ID en retard.
     */
    connectedCallback() {
        if (this.recordId) {
            this._loadData();
        }
    }

    /* Si recordId n'était pas dispo au connectedCallback (parent late-binding),
     * le setter @api le capte dès qu'il arrive.
     */
    get recordId() { return this._recordId; }
    set recordId(val) {
        this._recordId = val;
        if (val) this._loadData();
    }
    _recordId;

    async _loadData() {
        this._isLoading = true;
        try {
            const [parametrage, docs] = await Promise.all([
                getDocumentsParametrage({ missionId: this._recordId }),
                getDocumentsMission({ missionId: this._recordId }),
            ]);
            this._parametrage = parametrage || [];
            this._docsMission = docs        || [];
        } catch (e) {
            console.error('DocumentUploader _loadData :', e);
        } finally {
            this._isLoading = false;
        }
    }

    /* Wire gardé pour le refreshApex post-upload */
    @wire(getDocumentsMission, { missionId: '$_recordId' })
    wiredDocs(result) {
        this._wiredDocsResult = result;
        /* On ne met PAS à jour _docsMission ici pour éviter l'écrasement
         * lors du premier rendu avec recordId undefined.
         * _loadData() s'en charge. refreshApex() l'utilise après upload. */
        if (result.data && this._parametrage.length > 0) {
            this._docsMission = result.data;
        }
    }

    /* ═══ GETTERS ═══ */
    get typologies()      { return this._parametrage; }
    get hasTypologies()   { return this._parametrage.length > 0; }
    get hasSelection()    { return !!this._selectedId; }
    get isLoading()       { return this._isLoading; }

    get selectedTypo() {
        if (!this._selectedId) return null;
        const p = this._parametrage.find(x => x.Id === this._selectedId);
        if (!p) return null;
        const acceptTypes = (p.Type_Fichier__c || '')
            .split(/[,;]/).map(t => t.trim()).filter(Boolean)
            .map(t => t.startsWith('.') ? t : '.' + t).join(',') || '*';
        return { ...p, acceptTypes };
    }

    get pendingFiles() {
        return this._pendingFiles.map(pf => ({
            ...pf,
            isWaiting  : pf.status === 'waiting',
            isUploading: pf.status === 'uploading',
            isDone     : pf.status === 'done',
            isError    : pf.status === 'error',
            canRemove  : pf.status !== 'uploading',
            barStyle   : `width:${pf.pct}%`,
        }));
    }

    get hasPendingFiles()     { return this._pendingFiles.length > 0; }
    get limitReached()        { return this._pendingFiles.length >= MAX_FILES; }
    get isSending()           { return this._isSending; }
    get hasError()            { return !!this._errorMsg; }
    get errorMsg()            { return this._errorMsg; }
    get pendingWaitingCount() { return this._pendingFiles.filter(f => f.status === 'waiting').length; }
    get dropClass()           { return `drop-zone${this._isDragOn ? ' drag-on' : ''}`; }

    get transmisFiles() {
        const typoMap = {};
        this._parametrage.forEach(p => { typoMap[p.Id] = p.Nom_Document__c; });
        return this._docsMission
            .filter(d => d.Statut__c === 'Succès' && d.ID_Alfresco__c)
            .map(d => {
                const { icon, cls } = extInfo(d.Nom_Fichier__c);
                return {
                    ...d,
                    iconName  : icon,
                    gIconClass: `g-icon ${cls}`,
                    typoLabel : typoMap[d.Parametrage_Document__c] || '—',
                    dateFmt   : fmtDate(d.Date_Upload__c),
                    canView   : true,
                };
            });
    }

    get hasTransmis() { return this.transmisFiles.length > 0; }

    /* ═══ SÉLECTEUR ═══ */
    handleTypoSelect(evt) {
        this._selectedId   = evt.target.value || null;
        this._pendingFiles = [];
        this._errorMsg     = '';
    }

    /* ═══ DRAG & DROP ═══ */
    handleDragOver(evt)  { evt.preventDefault(); this._isDragOn = true; }
    handleDragLeave()    { this._isDragOn = false; }
    handleDrop(evt) {
        evt.preventDefault();
        this._isDragOn = false;
        this._addFiles(Array.from(evt.dataTransfer.files));
    }

    handleZoneClick() {
        const input = this.template.querySelector('.file-input');
        if (input) input.click();
    }

    handleFileChange(evt) {
        this._addFiles(Array.from(evt.target.files));
        evt.target.value = '';
    }

    /* ═══ AJOUT FICHIERS ═══ */
    _addFiles(files) {
        const slots = MAX_FILES - this._pendingFiles.length;
        if (slots <= 0) return;
        const toAdd = files.slice(0, slots).map(f => {
            const { icon, cls } = extInfo(f.name);
            return { uid: uid(), file: f, name: f.name, iconName: icon, iconClass: `pf-icon ${cls}`, status: 'waiting', pct: 0 };
        });
        this._pendingFiles = [...this._pendingFiles, ...toAdd];
        this._errorMsg     = '';
    }

    /* ═══ SUPPRIMER FICHIER ═══ */
    handleRemoveFile(evt) {
        const fileUid      = evt.currentTarget.dataset.uid;
        this._pendingFiles = this._pendingFiles.filter(f => f.uid !== fileUid);
    }

    /* ═══ ENVOI ═══ */
    async handleSendAll() {
        const param = this.selectedTypo;
        if (!param) return;
        const toSend = this._pendingFiles.filter(f => f.status === 'waiting');
        if (toSend.length === 0) return;

        this._isSending = true;
        this._errorMsg  = '';

        for (const pf of toSend) {
            await this._uploadOne(pf, param);
        }

        this._isSending    = false;
        this._pendingFiles = this._pendingFiles.filter(f => f.status !== 'done');
        await this._refreshDocs();
    }

    async _uploadOne(pf, param) {
        this._updateFile(pf.uid, { status: 'uploading', pct: 10 });
        try {
            const docId = await createDocument({
                missionId     : this._recordId,
                parametrageId : param.Id,
                nomFichier    : pf.name,
                typeFichier   : pf.file.type || '',
                codeDocument  : param.Code_Document__c   || '',
                categorieCode : param.Categorie_Code__c  || '',
                categorieLabel: param.Categorie_Label__c || '',
                champsValues  : '',
            });
            this._updateFile(pf.uid, { pct: 40 });

            const base64 = await toBase64(pf.file);
            this._updateFile(pf.uid, { pct: 65 });

            await uploadToGED({
                documentId   : docId,
                base64Data   : base64,
                fileName     : pf.name,
                mimeType     : pf.file.type || 'application/octet-stream',
                typeDocument : param.Code_Document__c   || '',
                category     : param.Categorie_Code__c  || '',
                categoryLabel: param.Categorie_Label__c || '',
            });
            this._updateFile(pf.uid, { status: 'done', pct: 100 });

        } catch (err) {
            const msg = err?.body?.message || err?.message || 'Erreur inconnue';
            this._updateFile(pf.uid, { status: 'error', pct: 0 });
            this._errorMsg = msg;
        }
    }

    _updateFile(fileUid, patch) {
        this._pendingFiles = this._pendingFiles.map(f =>
            f.uid === fileUid ? { ...f, ...patch } : f
        );
    }

    async _refreshDocs() {
        try {
            await refreshApex(this._wiredDocsResult);
        } catch (e) {
            // fallback impératif
            try {
                this._docsMission = await getDocumentsMission({ missionId: this._recordId });
            } catch (e2) {
                console.error('Refresh docs :', e2);
            }
        }
    }

    /* ═══ VISUALISATION ═══ */
    async handleView(evt) {
        const alfrescoId    = evt.currentTarget.dataset.alfresco;
        const name          = evt.currentTarget.dataset.name || 'Document';
        this.modalTitle     = name;
        this.modalUrl       = '';
        this.modalIsLoading = true;
        this.modalIsPdf     = false;
        this.showModal      = true;
        try {
            const result        = await getDocumentContent({ alfrescoId });
            this.modalUrl       = result.dataUrl;
            this.modalIsPdf     = (result.mimeType || '').includes('pdf');
            this.modalIsLoading = false;
        } catch (err) {
            console.error('Visualisation :', err);
            this.showModal = false;
        }
    }

    closeModal() { this.showModal = false; this.modalUrl = ''; }
    stopProp(evt){ evt.stopPropagation(); }
}