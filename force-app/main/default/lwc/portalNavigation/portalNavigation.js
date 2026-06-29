import { LightningElement, api, track } from 'lwc';
import basePath from '@salesforce/community/basePath';

export default class PortalNavigation extends LightningElement {
    /** true = intégré dans prestataireHome (flex), false = colonne Experience (fixe) */
    @api embedded = false;

    @track selectedItem = 'dashboard';
    @track isExpanded = true; // Ouvert par défaut

    // Getters pour les classes CSS
    get dashboardClass()  { return this.navItemClass('dashboard');  }
    get missionsClass()   { return this.navItemClass('missions');   }
    get honorairesClass() { return this.navItemClass('honoraires'); }

    get toggleIcon() {
        return this.isExpanded ? 'utility:chevronleft' : 'utility:chevronright';
    }

    get toggleTitle() {
        return this.isExpanded ? 'Réduire le menu' : 'Étendre le menu';
    }

    navItemClass(id) {
        return `nav-item ${this.selectedItem === id ? 'is-active' : ''}`;
    }

    connectedCallback() {
        this._detectActiveItem();
        this._applyHostClasses();
        const saved = localStorage.getItem('sidebarExpanded');
        if (saved !== null) {
            this.isExpanded = saved === 'true';
            this._applyHostClasses();
        }
    }

    renderedCallback() {
        this._applyHostClasses();
    }

    _applyHostClasses() {
        const host = this.template.host;
        host.classList.toggle('sidebar-expanded', this.isExpanded);
        host.classList.toggle('nav-embedded', this.embedded === true || this.embedded === '');
        this._syncLayoutVars();
    }

    _syncLayoutVars() {
        const embedded = this.embedded === true || this.embedded === '';
        const width = embedded ? (this.isExpanded ? '260px' : '72px') : '0px';
        document.documentElement.style.setProperty('--portal-sidebar-width', width);
        document.documentElement.style.setProperty('--portal-header-height', '64px');
        document.documentElement.classList.toggle('portal-has-sidebar', embedded);
    }

    disconnectedCallback() {
        if (this.embedded === true || this.embedded === '') {
            document.documentElement.style.setProperty('--portal-sidebar-width', '0px');
            document.documentElement.classList.remove('portal-has-sidebar');
        }
    }

    _detectActiveItem() {
        const path = window.location.pathname || '';
        if (path.includes('/accueil')) {
            this.selectedItem = 'dashboard';
        } else if (path === '/' || path.endsWith('/s') || path.endsWith('/s/')) {
            this.selectedItem = 'missions';
        } else if (path.includes('/mes-honoraires')) {
            this.selectedItem = 'honoraires';
        }
    }

    toggleSidebar() {
        this.isExpanded = !this.isExpanded;
        this._applyHostClasses();
        localStorage.setItem('sidebarExpanded', this.isExpanded);
    }

    handleNavClick(event) {
        event.stopPropagation();
        const id = event.currentTarget.dataset.id;
        this.selectedItem = id;

        const root = (basePath || '').replace(/\/+$/, '');
        const urls = {
            'dashboard'  : `${root}/accueil`,
            'missions'   : `${root}/`,
            'honoraires' : `${root}/mes-honoraires`,
        };

        const target = urls[id];
        if (target) {
            window.location.href = target;
        }

        this.dispatchEvent(new CustomEvent('navchange', { detail: { itemId: id } }));
    }
}