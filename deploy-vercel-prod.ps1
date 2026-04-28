$ErrorActionPreference = 'Stop'

flutter pub get
flutter build web --no-wasm-dry-run
Copy-Item -Path 'vercel.static.json' -Destination 'build\web\vercel.json' -Force
vercel build/web --prod
