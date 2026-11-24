<?php

namespace App\Modulos\MOB\Http\Controllers;

use App\Modulos\MOB\Services\VistaApp;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\Rule;

/**
 * Vista de la app: el colegio la edita en la web (Configuración → Vista de la app) y la app la lee
 * al abrir y cada vez que vuelve al frente.
 */
class VistaAppController
{
    public function __construct(private VistaApp $vista) {}

    public function show(): JsonResponse
    {
        return response()->json($this->vista->leer());
    }

    public function update(Request $request): JsonResponse
    {
        $d = $request->validate([
            'bienvenida' => ['nullable', 'string', 'max:80'],
            'tarjetas' => ['required', 'array', 'max:'.count(VistaApp::TARJETAS)],
            'tarjetas.*.clave' => ['required', 'distinct', Rule::in(VistaApp::TARJETAS)],
            'tarjetas.*.visible' => ['required', 'boolean'],
            'servicios_ocultos' => ['present', 'array'],
            'servicios_ocultos.*' => ['distinct', Rule::in(VistaApp::SERVICIOS)],
            'banner' => ['required', 'array'],
            'banner.activo' => ['required', 'boolean'],
            'banner.titulo' => ['nullable', 'string', 'max:80', 'required_if:banner.activo,true'],
            'banner.texto' => ['nullable', 'string', 'max:200'],
            'banner.enlace' => ['nullable', 'url:https,http', 'max:300'],
            'banner.texto_enlace' => ['nullable', 'string', 'max:30'],
            'banner.desde' => ['nullable', 'date_format:Y-m-d'],
            'banner.hasta' => ['nullable', 'date_format:Y-m-d', 'after_or_equal:banner.desde'],
        ], [
            'banner.titulo.required_if' => 'Escribe el título del anuncio para mostrarlo.',
            'banner.enlace.url' => 'El enlace debe empezar con https://',
            'banner.hasta.after_or_equal' => 'La fecha de fin no puede ser antes del inicio.',
        ]);

        return response()->json($this->vista->guardar($d, (int) $request->user()->id));
    }

    public function subirImagen(Request $request): JsonResponse
    {
        $d = $request->validate(
            ['imagen' => ['required', 'file', 'max:2048', 'mimes:png,jpg,jpeg,webp', 'dimensions:min_width=320,min_height=120,max_width=4000,max_height=4000']],
            ['imagen.required' => 'Elige una imagen.', 'imagen.max' => 'La imagen debe pesar menos de 2 MB.', 'imagen.mimes' => 'La imagen debe ser PNG, JPG o WEBP.',
                'imagen.dimensions' => 'La imagen debe medir al menos 320 × 120 píxeles (recomendado 1200 × 500).'],
        );

        return response()->json($this->vista->guardarImagen($d['imagen'], (int) $request->user()->id));
    }

    public function quitarImagen(): JsonResponse
    {
        return response()->json($this->vista->quitarImagen());
    }

    /** Lo que pinta la app: marca de la plataforma y la vista elegida por el colegio. */
    public function app(): JsonResponse
    {
        return response()->json($this->vista->paraApp());
    }

    public function imagen(): Response
    {
        $archivo = $this->vista->imagen();
        abort_if(! $archivo, 404);
        $contenido = Storage::disk($archivo->disco)->get($archivo->ruta);
        abort_if($contenido === null, 404);

        return response($contenido, 200, ['Content-Type' => $archivo->mime, 'Cache-Control' => 'private, max-age=300', 'X-Content-Type-Options' => 'nosniff']);
    }
}
