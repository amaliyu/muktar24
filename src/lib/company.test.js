import { it, expect } from 'vitest'
import * as company from './company'

it('holds the official contact details (MD, 21 Dec 2026)', () => {
  expect(company.COMPANY_ADDRESS).toBe('No 1 Bmoko Village Road, off Tipper Garage, beside Istanbul Quarry, Dutse, Bwari Expressway, Abuja, FCT')
  expect(company.COMPANY_ADDRESS_SHORT).toBe('No 1 Bmoko Village Road, Dutse, Bwari Expressway, Abuja')
  expect(company.COMPANY_PHONES).toEqual(['+234 905 554 4433', '+234 703 064 7949'])
  expect(company.COMPANY_EMAIL).toBe('info@abujaprecast.com')
  expect(company.COMPANY_WEBSITE).toBe('www.abujaprecast.com')
  expect(company.COMPANY_RC).toBe('1838184')
  expect(company.COMPANY_NAME).toBe('Abuja Precast Concrete Limited')
  expect(company.COMPANY_NAME_CAPS).toBe('ABUJA PRECAST CONCRETE LIMITED')
  expect(company.COMPANY_NAME_SHORT).toBe('ABUJA PRECAST CONCRETE LTD')
  expect(company.COMPANY_PHONE_TEXT).toBe('+234 905 554 4433, +234 703 064 7949')
  expect(company.contactLine()).toBe('Tel: +234 905 554 4433, +234 703 064 7949   |   Email: info@abujaprecast.com')
})
