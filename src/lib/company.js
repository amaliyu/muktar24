// Official company contact details (MD, 21 Dec 2026). The only place they are
// written: every PDF and screen imports them from here (task b31).
export const COMPANY_NAME = 'Abuja Precast Concrete Limited'
export const COMPANY_NAME_CAPS = 'ABUJA PRECAST CONCRETE LIMITED'
export const COMPANY_NAME_SHORT = 'ABUJA PRECAST CONCRETE LTD'
export const COMPANY_RC = '1838184'
export const COMPANY_ADDRESS = 'No 1 Bmoko Village Road, off Tipper Garage, beside Istanbul Quarry, Dutse, Bwari Expressway, Abuja, FCT'
export const COMPANY_ADDRESS_SHORT = 'No 1 Bmoko Village Road, Dutse, Bwari Expressway, Abuja'
export const COMPANY_PHONES = ['+234 905 554 4433', '+234 703 064 7949']
export const COMPANY_PHONE_TEXT = COMPANY_PHONES.join(', ')
export const COMPANY_EMAIL = 'info@abujaprecast.com'
export const COMPANY_WEBSITE = 'www.abujaprecast.com'

// "Tel: …<sep>Email: …" for document footers.
export const contactLine = (sep = '   |   ') => `Tel: ${COMPANY_PHONE_TEXT}${sep}Email: ${COMPANY_EMAIL}`
