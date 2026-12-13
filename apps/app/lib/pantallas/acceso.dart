import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../nucleo/sesion.dart';
import '../tema/paleta.dart';
import '../widgets/comunes.dart';

// Antes de entrar: ingreso con DNI o correo, recuperar la contraseña, segundo factor y elegir colegio.

class _Marco extends ConsumerWidget {
  const _Marco({required this.titulo, this.subtitulo, required this.children, this.logo = false});

  final String titulo;
  final String? subtitulo;
  final List<Widget> children;
  final bool logo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    return Scaffold(
      backgroundColor: tema.c.fondo,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
          children: [
            Row(
              spacing: 12,
              children: [
                if (logo) Escudo.edunova(52),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(titulo, style: tema.f(logo ? 28 : 24, peso: FontWeight.w700)),
                  ),
                ),
              ],
            ),
            if (subtitulo != null) ...[const SizedBox(height: 10), Text(subtitulo!, style: tema.f(15, color: tema.c.suave).copyWith(height: 1.4))],
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }
}

class Ingreso extends ConsumerStatefulWidget {
  const Ingreso({super.key});

  @override
  ConsumerState<Ingreso> createState() => _IngresoState();
}

class _IngresoState extends ConsumerState<Ingreso> with Envio {
  final _usuario = TextEditingController();
  final _clave = TextEditingController();
  var _verClave = false;

  @override
  void initState() {
    super.initState();
    _usuario.addListener(() => setState(() {}));
    _clave.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _usuario.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _ingresar() => ejecutar(() => ref.read(sesionProvider.notifier).ingresar(_usuario.text.trim(), _clave.text));

  @override
  Widget build(BuildContext context) {
    final listo = _usuario.text.trim().isNotEmpty && _clave.text.isNotEmpty;
    return _Marco(
      titulo: 'Edunova',
      logo: true,
      subtitulo: 'Ingresa con tu DNI o correo. Es la misma cuenta que usas en la web del colegio.',
      children: [
        Hoja(
          children: [
            TextField(
              key: const Key('usuario'),
              controller: _usuario,
              decoration: const InputDecoration(labelText: 'DNI o correo'),
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
            ),
            TextField(
              key: const Key('clave'),
              controller: _clave,
              obscureText: !_verClave,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => listo ? _ingresar() : null,
              decoration: InputDecoration(
                labelText: 'Contraseña',
                suffixIcon: IconButton(
                  tooltip: _verClave ? 'Ocultar contraseña' : 'Mostrar contraseña',
                  icon: Icon(_verClave ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _verClave = !_verClave),
                ),
              ),
            ),
            MensajeError(error),
            BotonGrande(titulo: 'Ingresar', cargando: enviando, alPulsar: listo ? _ingresar : null),
            if (ref.watch(sesionProvider.select((e) => e.huellaPendiente)))
              BotonBorde(titulo: 'Entrar con huella', icono: Icons.fingerprint, alPulsar: () => ref.read(sesionProvider.notifier).entrarConHuella()),
            TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Recuperar(usuario: _usuario.text.trim()))),
              child: const Text('¿Olvidaste tu contraseña?'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Envía al correo el enlace para crear una contraseña nueva (se abre en la web del colegio).
class Recuperar extends ConsumerStatefulWidget {
  const Recuperar({super.key, this.usuario = ''});

  final String usuario;

  @override
  ConsumerState<Recuperar> createState() => _RecuperarState();
}

class _RecuperarState extends ConsumerState<Recuperar> with Envio {
  late final _usuario = TextEditingController(text: widget.usuario);
  String? _hecho;

  @override
  void dispose() {
    _usuario.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    return _Marco(
      titulo: 'Recuperar contraseña',
      subtitulo: 'Te enviaremos a tu correo un enlace para crear una contraseña nueva.',
      children: [
        Hoja(
          children: [
            if (_hecho != null) ...[
              Text(_hecho!, key: const Key('hecho'), style: tema.f(16).copyWith(height: 1.4)),
              BotonGrande(titulo: 'Volver a ingresar', alPulsar: () => Navigator.of(context).pop()),
            ] else ...[
              TextField(
                controller: _usuario,
                decoration: const InputDecoration(labelText: 'DNI o correo'),
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
              ),
              MensajeError(error),
              BotonGrande(
                titulo: 'Enviar enlace',
                cargando: enviando,
                alPulsar: () => ejecutar(() async {
                  final mensaje = await ref.read(sesionProvider.notifier).recuperar(_usuario.text.trim());
                  if (mounted) setState(() => _hecho = mensaje);
                }),
              ),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Volver')),
            ],
          ],
        ),
      ],
    );
  }
}

class DosPasos extends ConsumerStatefulWidget {
  const DosPasos({super.key});

  @override
  ConsumerState<DosPasos> createState() => _DosPasosState();
}

class _DosPasosState extends ConsumerState<DosPasos> with Envio {
  final _codigo = TextEditingController();

  @override
  void initState() {
    super.initState();
    _codigo.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Marco(
    titulo: 'Verificación en dos pasos',
    subtitulo: 'Escribe el código de 6 dígitos de tu app de autenticación o uno de tus códigos de respaldo.',
    children: [
      Hoja(
        children: [
          TextField(
            controller: _codigo,
            maxLength: 11,
            keyboardType: TextInputType.visiblePassword,
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: const InputDecoration(labelText: 'Código', counterText: ''),
          ),
          MensajeError(error),
          BotonGrande(
            titulo: 'Verificar',
            cargando: enviando,
            alPulsar: _codigo.text.trim().length < 6 ? null : () => ejecutar(() => ref.read(sesionProvider.notifier).verificarDosPasos(_codigo.text.trim())),
          ),
          OutlinedButton(onPressed: () => ref.read(sesionProvider.notifier).salir(), child: const Text('Salir')),
        ],
      ),
    ],
  );
}

/// Para cuando la cuenta no puede seguir en la app (sin colegio o con el segundo factor por activar).
class AvisoSesion extends ConsumerWidget {
  const AvisoSesion({super.key, required this.titulo, required this.texto});

  final String titulo;
  final String texto;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Marco(
    titulo: titulo,
    subtitulo: texto,
    children: [OutlinedButton(onPressed: () => ref.read(sesionProvider.notifier).salir(), child: const Text('Salir'))],
  );
}

class ElegirColegio extends ConsumerStatefulWidget {
  const ElegirColegio({super.key});

  @override
  ConsumerState<ElegirColegio> createState() => _ElegirColegioState();
}

class _ElegirColegioState extends ConsumerState<ElegirColegio> with Envio {
  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final sesion = ref.watch(sesionProvider).sesion;
    if (sesion == null) return const SizedBox.shrink();
    return _Marco(
      titulo: 'Hola, ${sesion.usuario.nombres}',
      subtitulo: 'Elige el colegio con el que quieres entrar. Puedes cambiarlo después.',
      children: [
        for (final c in sesion.colegios) ...[
          Material(
            color: tema.c.tarjeta,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: tema.c.borde),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              title: Text(c.nombre, style: tema.f(17, peso: FontWeight.w600)),
              subtitle: Text(c.roles.join(', '), style: tema.f(14, color: tema.c.suave)),
              trailing: Icon(Icons.chevron_right, color: tema.c.suave),
              enabled: !enviando,
              onTap: () => ejecutar(() => ref.read(sesionProvider.notifier).elegirColegio(c.id)),
            ),
          ),
          const SizedBox(height: 12),
        ],
        MensajeError(error),
        if (enviando) const Center(child: CircularProgressIndicator()),
        OutlinedButton(onPressed: () => ref.read(sesionProvider.notifier).salir(), child: const Text('Salir')),
      ],
    );
  }
}
