import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'config.dart';
import 'tema/tema.dart';
import 'tema/tokens.dart';

// Base de la app de Edunova en Flutter. Por ahora muestra la marca
// y confirma que llega al servidor; el ingreso y la navegación por rol llegan en F1.

void main() => runApp(const EdunovaApp());

class EdunovaApp extends StatelessWidget {
  const EdunovaApp({super.key, this.comprobar = comprobarServidor});

  /// Cómo se consulta el estado del servidor (las pruebas lo reemplazan).
  final Future<EstadoServidor> Function() comprobar;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Edunova',
    debugShowCheckedModeBanner: false,
    theme: temaEdunova(),
    home: Bienvenida(comprobar: comprobar),
  );
}

enum EstadoServidor { consultando, enLinea, conProblemas, sinConexion }

/// Consulta GET /salud de la API: «ok» si la base, Redis y la cola responden.
Future<EstadoServidor> comprobarServidor() async {
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final r = await (await cliente.getUrl(Uri.parse('$apiUrl/salud'))).close().timeout(const Duration(seconds: 10));
    final cuerpo = jsonDecode(await r.transform(utf8.decoder).join()) as Map<String, dynamic>;
    return r.statusCode == 200 && cuerpo['estado'] == 'ok' ? EstadoServidor.enLinea : EstadoServidor.conProblemas;
  } on Exception {
    return EstadoServidor.sinConexion;
  } finally {
    cliente.close();
  }
}

class Bienvenida extends StatefulWidget {
  const Bienvenida({super.key, required this.comprobar});

  final Future<EstadoServidor> Function() comprobar;

  @override
  State<Bienvenida> createState() => _BienvenidaState();
}

class _BienvenidaState extends State<Bienvenida> {
  EstadoServidor _estado = EstadoServidor.consultando;

  @override
  void initState() {
    super.initState();
    _consultar();
  }

  Future<void> _consultar() async {
    setState(() => _estado = EstadoServidor.consultando);
    final e = await widget.comprobar();
    if (mounted) setState(() => _estado = e);
  }

  @override
  Widget build(BuildContext context) {
    final (texto, color) = switch (_estado) {
      EstadoServidor.consultando => ('Consultando el servidor…', Tokens.texto2),
      EstadoServidor.enLinea => ('Conectado con el servidor', Tokens.limaTinta),
      EstadoServidor.conProblemas => ('El servidor responde con problemas', Tokens.ambar),
      EstadoServidor.sinConexion => ('Sin conexión con el servidor', Tokens.rojo),
    };
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 40),
              Row(
                children: [
                  ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.asset('assets/imagenes/logo.png', width: 64, height: 64)),
                  const SizedBox(width: 16),
                  Text('Edunova', style: estilo(30, peso: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 24),
              Text('Estamos preparando la nueva app. Muy pronto podrás ingresar con tu DNI o correo.', style: estilo(17, color: Tokens.texto2)),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(_estado == EstadoServidor.enLinea ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, color: color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          texto,
                          key: const Key('estado'),
                          style: estilo(16, peso: FontWeight.w600, color: color),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              if (_estado != EstadoServidor.consultando) FilledButton(onPressed: _consultar, child: const Text('Volver a consultar')),
            ],
          ),
        ),
      ),
    );
  }
}
