import { redirect } from 'next/navigation';

// «Ingresar» lleva directo al ingreso de la web de gestión: ahí cada persona entra con su DNI o
// correo y la cuenta decide a dónde va (su colegio, la vista de la familia o la consola de Edunova).
// Esta ruta queda para los enlaces antiguos.
const URL_APP = process.env.EDUNOVA_WEB_URL ?? 'http://localhost:5174';

export default function Ingresar() {
  redirect(URL_APP);
}
