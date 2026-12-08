import { LightningElement, api } from 'lwc';
import { setDefaultValue, convertStringToBoolean } from 'c/componentHelperClass';

export default class HotServiceProviderSAHighlightPanelButton extends LightningElement {
    @api id;
    @api name;
    @api autofocus;
    @api disabled;
    @api type;
    @api value;
    @api title;
    @api buttonStyling;
    @api buttonLabel;
    @api ariaLabel;
    @api desktopStyle;
    @api mobileStyle;
    @api isLoading;
    @api size;

    get buttonClass() {
        let buttonStyle = this.buttonStyling ? this.buttonStyling.toLowerCase() : 'primary';
        if (!['primary', 'secondary', 'tertiary', 'danger'].includes(buttonStyle)) {
            buttonStyle = 'primary';
        }
        let buttonSize = this.size ? this.size.toLowerCase() : 'medium';
        if (!['medium', 'small', 'xsmall'].includes(buttonSize)) {
            buttonSize = 'medium';
        }
        let classes =
            'navds-button navds-button--' + buttonStyle + ' navds-button--' + buttonSize + ' navds-body-short';
        if (this.isLoadingActive) {
            classes += ' navds-button--loading';
        }
        return classes;
    }

    get loaderClass() {
        const buttonStyle = this.buttonStyling ? this.buttonStyling.toLowerCase() : 'primary';
        const isDarkButton = buttonStyle === 'danger';
        const variantClass = isDarkButton ? 'navds-loader--inverted' : 'navds-loader--interaction';
        return 'navds-loader navds-loader--small ' + variantClass + ' navds-loader--transparent';
    }

    handleClick(event) {
        this.dispatchEvent(
            new CustomEvent('buttonclick', {
                detail: event.target.value,
                bubbles: true,
                composed: true
            })
        );
    }

    @api focusButton() {
        const button = this.template.querySelector('button');
        if (button && !this.isLoadingActive) {
            button.focus();
        }
    }

    get ariaLabelValue() {
        return this.ariaLabel === undefined ? this.buttonLabel : this.ariaLabel;
    }

    get setDefaultId() {
        return setDefaultValue(this.id, 'button');
    }

    get setDefaultName() {
        return setDefaultValue(this.name, 'button');
    }

    get setDefaultAutofocus() {
        return convertStringToBoolean(this.autofocus);
    }

    get setDefaultDisabled() {
        return convertStringToBoolean(this.disabled) || this.isLoadingActive;
    }

    get setDefaultValue() {
        return setDefaultValue(this.value, 'defaultValue');
    }

    get setDefaultType() {
        return setDefaultValue(this.type, 'button');
    }

    get setDefaultStyle() {
        const style = window.screen.width < 576 ? this.mobileStyle : this.desktopStyle;
        return setDefaultValue(style, '');
    }

    get isLoadingActive() {
        return convertStringToBoolean(this.isLoading);
    }
}
