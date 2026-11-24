import { describe, expect, it } from 'vitest';
import { LOGO_EDUNOVA, logoDe } from './logo';

describe('logo del colegio', () => {
  it('usa el logo de Edunova mientras el colegio no suba el suyo', () => {
    expect(logoDe(null)).toEqual({ src: LOGO_EDUNOVA, propio: false });
    expect(logoDe('blob:logo-colegio')).toEqual({ src: 'blob:logo-colegio', propio: true });
    // Vite lo entrega como archivo o, por ser pequeño, como data URI.
    expect(LOGO_EDUNOVA).toMatch(/logo-edunova|^data:image\/svg/);
  });
});
