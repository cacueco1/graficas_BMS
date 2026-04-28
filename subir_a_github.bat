# Script para subir todo el proyecto a GitHub

# 1. Inicializa git si no existe
git init

# 2. Agrega todos los archivos (incluyendo ejemplos, imágenes y logs)
git add .

# 3. Haz commit de todos los archivos
git commit -m "Subida completa del proyecto: código, ejemplos, imágenes y logs"

# 4. Configura el repositorio remoto (ajusta la URL si es necesario)
git remote add origin https://github.com/cacueco1/graficas_BMS.git
# Si ya existe el remoto, usa:
# git remote set-url origin https://github.com/cacueco1/graficas_BMS.git

# 5. Sube todo a GitHub (puede pedir usuario y token)
git push --set-upstream origin master --force

# Si tu rama principal es 'main', cambia 'master' por 'main'.

# Si tienes autenticación de dos factores, usa tu token de GitHub como contraseña.