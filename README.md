# UMBRA

Versión web de **UMBRA: La arena de los olvidados**.

## Publicar con GitHub Pages

Este repositorio ya contiene el archivo principal `index.html` en la raíz. Para activar la web:

1. Abre **Settings** en este repositorio.
2. En el menú lateral, entra en **Pages**.
3. En **Build and deployment**, selecciona **Deploy from a branch**.
4. En **Branch**, selecciona `main` y la carpeta `/(root)`.
5. Pulsa **Save**.
6. Espera a que GitHub complete la primera publicación. La dirección aparecerá en esa misma pantalla.

La dirección esperada será:

https://rafaelg-cyber.github.io/Umbra/

## Actualizar el juego

Para publicar una actualización:

1. Reemplaza `index.html` por la nueva versión.
2. Haz commit del cambio en la rama `main`.
3. GitHub Pages volverá a publicar el sitio en la misma dirección.

No hace falta instalar Node.js, paquetes ni herramientas de compilación.

## Estado de esta migración

Esta primera etapa publica el juego como una página web estática. Las cuentas del juego todavía usan almacenamiento local del navegador; no son cuentas globales. La autenticación centralizada, los guardados en la nube y los rankings se añadirán en una etapa posterior.

## Privacidad

Este repositorio es público, por lo que el código fuente puede ser consultado por otras personas. No guardes contraseñas, claves API, tokens ni secretos en el repositorio.
