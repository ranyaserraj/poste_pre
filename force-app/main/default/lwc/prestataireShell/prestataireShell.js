import { LightningElement } from 'lwc';

/**
 * Layout portail : sidebar (pleine hauteur) + colonne droite (navbar + contenu).
 */
export default class PrestataireShell extends LightningElement {
    connectedCallback() {
        this._syncLayoutVars();
        requestAnimationFrame(() => this._hideThemeHeaderDuplicate());
    }

    renderedCallback() {
        this._hideThemeHeaderDuplicate();
    }

    disconnectedCallback() {
        document.querySelectorAll('[data-prestataire-hidden-header="true"]').forEach((el) => {
            el.style.removeProperty('display');
            el.removeAttribute('data-prestataire-hidden-header');
        });
    }

    _syncLayoutVars() {
        const expanded = localStorage.getItem('sidebarExpanded') !== 'false';
        const width = expanded ? '260px' : '72px';
        document.documentElement.style.setProperty('--portal-sidebar-width', width);
        document.documentElement.style.setProperty('--portal-header-height', '64px');
        document.documentElement.classList.add('portal-has-sidebar');
    }

    _hideThemeHeaderDuplicate() {
        const internalHeader = this.template.querySelector('c-portal-header');
        document.querySelectorAll('c-portal-header').forEach((el) => {
            if (el === internalHeader) {
                return;
            }
            let node = el;
            for (let depth = 0; depth < 12 && node; depth += 1) {
                node = node.parentElement;
                if (!node || node === document.body) {
                    break;
                }
                const isHeaderRegion =
                    node.getAttribute?.('name') === 'header' ||
                    node.getAttribute?.('data-region-name') === 'header' ||
                    node.classList?.contains('themeHeader') ||
                    node.classList?.contains('comm-layout-header');
                if (isHeaderRegion) {
                    node.style.setProperty('display', 'none', 'important');
                    node.style.setProperty('min-height', '0', 'important');
                    node.style.setProperty('height', '0', 'important');
                    node.style.setProperty('padding', '0', 'important');
                    node.style.setProperty('margin', '0', 'important');
                    node.setAttribute('data-prestataire-hidden-header', 'true');
                    break;
                }
            }
        });
    }
}
