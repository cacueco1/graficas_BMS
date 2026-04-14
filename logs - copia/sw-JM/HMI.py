# -*- coding: utf-8 -*-
"""
Created on Thu August 12 11:53:25 2025

@author: JoseMV (josmv1)
"""

import os
import sys
from PyQt6.QtWidgets import (QApplication, QWidget, QLabel, QPushButton, QVBoxLayout, QHBoxLayout,QPlainTextEdit,QListWidget,QDialog, QDialogButtonBox) # QVBoxLayout -> (Vertical Box Layout)  QHBoxLayout -> (Horizontal Box Layout)
from PyQt6.QtCore import Qt # Necesario para alinear texto
from PyQt6.QtCore import QObject, QThread, pyqtSignal
from PyQt6.QtGui import (QFont,QPixmap) # Opcional: para cambiar la fuente

#Imports scripts
# from BMS_SQLITE_DATABASE import *
# from Graphics import *

import Graphics
import BMS_SQLITE_DATABASE





#This is for the console in the windows
# class EmittingStream:
#     def __init__(self, text_edit):
#         self.text_edit = text_edit

#     def write(self, text):
#         self.text_edit.appendPlainText(text)

#     def flush(self):
#         pass  # Necesario para Python 3


class EmittingStream(QObject): # Ahora es un QObject para manejar señales
    text_written = pyqtSignal(str) # Creamos una señal

    def write(self, text):
        self.text_written.emit(str(text)) # Emitimos la señal en lugar de tocar el widget

    def flush(self):
        pass


class VentanaPrincipal(QWidget):
    """
    Clase que define la ventana principal de la aplicación.
    Hereda de QWidget, el componente base de cualquier interfaz.

    """
    def __init__(self):

        super().__init__()
        # Configurar el diseño (Layout) principal
        self.setWindowTitle("BMS DATA")
        self.setGeometry(200, 200, 600, 650) # (x, y, ancho, alto)
        self.layout_principal = QVBoxLayout()
        self.setLayout(self.layout_principal)
        #Para los hilos
        self.thread = None
        self.worker = None
        # Lista para guardar hilos activos y workers
        self.active_threads = []

        #For the background imagen 
        self.back_ground()
        #For all widgets
        self.buttom_ui()
        self.console_layout()


    def back_ground(self):

        #For the imagen path
        imagen_dir=os.path.dirname(os.path.abspath(__file__))
        self.aytana_path=os.path.join(imagen_dir,"Aytana.png")

        # QLabel como fondo
        self.background = QLabel(self)
        self.background.setGeometry(0, 0, self.width(), self.height())
        # Aplicar imagen
        self.pixmap_original = QPixmap(self.aytana_path)
        self.background.setPixmap(self.pixmap_original)
        self.background.setScaledContents(True)  # Escala la imagen al tamaño del QLabel
        # Enviar al fondo (por si hay widgets encima)
        self.background.lower()


    def buttom_ui(self):
        """Método para crear y añadir los widgets a la ventana."""

        #************************ Buttons (QPushButton) ********************

        # Layout horizontal SOLO para los botones
        bottom_layout = QHBoxLayout() # (Horizontal Box Layout) #Creamos un layout para poner los botones
        # Centrado automático (espacio a izquierda y derecha)
        bottom_layout.addStretch() # Empuja espacio a la izquierda



        #Update Button
        self.update_button = QPushButton("Update")
        self.update_button.setFixedSize(150, 50)

        self.update_button.clicked.connect(self.update_function)  #Conectar el evento 'clicked' del botón a un método

        #Graphics Buttton
        self.graphic_button = QPushButton("Graphics")
        self.graphic_button.setFixedSize(150, 50)
        self.graphic_button.clicked.connect(self.graphic_function)

        #Exporting button
        self.export_button=QPushButton('Export to .CSV')
        self.export_button.setFixedSize(150, 50)
        self.export_button.clicked.connect(self.export_function)

        # Añadir los widgets  buttom al Layout creado para los botones
        bottom_layout.addWidget(self.update_button)
        bottom_layout.addWidget(self.graphic_button)
        bottom_layout.addWidget(self.export_button)


        bottom_layout.addStretch()
        #Añadir layout de botones al layout principal
        #Empujar todo hacia arriba para que los botones queden abajo
        self.layout_principal.addStretch()  
        self.layout_principal.addLayout(bottom_layout)
        # self.layout_principal.addWidget(self.update_button)
        # self.layout_principal.addWidget(self.graphic_button)
        # self.layout_principal.addWidget(self.export_button)


    def labels_ui(self):
        pass
        #************************Etiquetas (QLabel)************************
        # self.etiqueta_1 = QLabel("SQLite DataBase")
        # self.etiqueta_1.setFont(QFont("Arial", 16)) # Establecer fuente más grande
        # self.etiqueta_1.setAlignment(Qt.AlignmentFlag.AlignCenter) # Centrar texto

        # Añadir los widgets  buttom al Layout creado para los botones
        # self.layout_principal.addWidget(self.etiqueta_1)

    # def cambiar_saludo(self):
    #     """Método que se ejecuta al hacer clic en el botón."""
    #     self.etiqueta_saludo.setText("¡El botón ha sido presionado! 🎉")
    #     self.etiqueta_saludo.setStyleSheet("color: blue;") # Aplicar un estilo CSS



    # def console_layout(self):
    #     #FOR THE CONSOLE IN THE WINDOWS
    #     #Creating the console
    #     self.console = QPlainTextEdit(self)
    #     self.console.setReadOnly(True)
    #     self.layout_principal.addWidget(self.console)


    #     # Redirigir print a la consola
    #     # sys.stdout = EmittingStream(self.console)
    #     # sys.stderr = EmittingStream(self.console)



    def console_layout(self):
        self.console = QPlainTextEdit(self)
        self.console.setReadOnly(True)
        self.layout_principal.addWidget(self.console)

        # Creamos el objeto de flujo
        self.stream = EmittingStream()
        # CONECTAMOS la señal al widget (esto es seguro porque Qt gestiona el salto entre hilos)
        self.stream.text_written.connect(self.console.appendPlainText)

        # Redirigimos
        sys.stdout = self.stream
        sys.stderr = self.stream

    def update_function(self):

        self.loading = LoadingDialog("Updating database...")
        self.loading.show()

        self.thread = QThread()
        self.worker = UpdateWorker()
        self.worker.moveToThread(self.thread)

        # Conexiones
        self.thread.started.connect(self.worker.run_database)
        self.worker.finished.connect(self.thread.quit)
        self.worker.finished.connect(self.worker.deleteLater)
        self.thread.finished.connect(self.thread.deleteLater)
        self.worker.finished.connect(self.loading.close)  # Cerrar loading al final
        self.worker.error.connect(lambda e: print("Error:", e))

        self.thread.start()




        # database=BMS_SQLITE_DATABASE.Acquire()
        # database.search_report()
        # pass

    def graphic_function(self):
        print('Graphic Function')

        self.loading = LoadingDialog("Updating Graphics...")
        self.loading.show()

        self.thread = QThread()
        self.worker = UpdateWorker()
        self.worker.moveToThread(self.thread)

        # Conexiones
        self.thread.started.connect(self.worker.run_graphic)
        self.worker.finished.connect(self.thread.quit)
        self.worker.finished.connect(self.worker.deleteLater)
        self.thread.finished.connect(self.thread.deleteLater)
        self.worker.finished.connect(self.loading.close)  # Cerrar loading al final
        self.worker.error.connect(lambda e: print("Error:", e))

        self.thread.start()


        # self.graphic_window = Graphics.graphic_bms()
        # self.graphic_window.rutine()
 
    # def  export_function(self): 
        
    #     selection_list= export_list_windows() #We create a class instance

    #     if selection_list.exec() == QDialog.DialogCode.Accepted:  #es un método que abre la ventana de diálogo y DETIENE la ejecución del programa hasta que el usuario la cierre. 
    #     #Se llama "bucle modal", significa que el programa se queda esperando a que el usuario haga clic en Aceptar o Cancelar.
    #     #QDialog.DialogCode.Accepted is the self.accept function result.
    #         # option_selected=selection_list.obtain_selection()
    #         option=selection_list.obtain_selection()
    #         print('option selected: ',option)


    #         self.loading = LoadingDialog("Obtaining .cvs Table...")
    #         self.loading.show()

    #         self.thread = QThread()
    #         self.worker = UpdateWorker()
    #         self.worker.moveToThread(self.thread)

    #         # Conexiones
    #         self.thread.started.connect(self.worker.run_table(option))
    #         self.worker.finished.connect(self.thread.quit)
    #         self.worker.finished.connect(self.worker.deleteLater)
    #         self.thread.finished.connect(self.thread.deleteLater)
    #         self.worker.finished.connect(self.loading.close)  # Cerrar loading al final
    #         self.worker.error.connect(lambda e: print("Error:", e))

    #         self.thread.start()


    #         # database=BMS_SQLITE_DATABASE.export_csv()
    #         # database.table_to_csv(option)
            
    #     else:
    #         print('option selected: No option selected', )



    # def export_function(self): 
    #     selection_list = export_list_windows()

    #     if selection_list.exec() == QDialog.DialogCode.Accepted:
    #         option = selection_list.obtain_selection()
    #         if not option: return

    #         print('Iniciando exportación de:', option)

    #         self.loading = LoadingDialog("Obtaining .csv Table...")
    #         self.loading.show()

    #         # Creamos instancias locales para que no se pisen con otras funciones
    #         thread = QThread()
    #         worker = UpdateWorker()
    #         worker.moveToThread(thread)
            
    #         # Guardamos la referencia para que no mueran por el recolector de basura
    #         self.active_threads.append((thread, worker))

    #         # Conexión correcta con lambda
    #         thread.started.connect(lambda: worker.run_table(option))
            
    #         # Limpieza
    #         worker.finished.connect(thread.quit)
    #         worker.finished.connect(worker.deleteLater)
    #         thread.finished.connect(thread.deleteLater)
    #         thread.finished.connect(lambda: self.active_threads.remove((thread, worker)))
            
    #         worker.finished.connect(self.loading.close)
    #         worker.error.connect(lambda e: print("Error en exportación:", e))

    #         thread.start()



    def export_function(self): 
        selection_list = export_list_windows()

        if selection_list.exec() == QDialog.DialogCode.Accepted:
            option = selection_list.obtain_selection()
            if not option: return

            # 1. Crear y mostrar el loading
            self.loading = LoadingDialog(f"Exporting {option}...")
            self.loading.show()
            
            # Forzar a la aplicación a que pinte la ventana ANTES de seguir
            QApplication.processEvents() 

            # 2. Configurar Hilo y Worker de forma segura
            self.thread = QThread()
            self.worker = UpdateWorker()
            self.worker.moveToThread(self.thread)

            # ¡OJO! Aquí usamos lambda para que NO se ejecute ahora, sino en el hilo
            self.thread.started.connect(lambda: self.worker.run_table(option))
            
            # 3. Conexiones de limpieza
            self.worker.finished.connect(self.thread.quit)
            self.worker.finished.connect(self.worker.deleteLater)
            self.thread.finished.connect(self.thread.deleteLater)
            self.worker.finished.connect(self.loading.close)
            
            # 4. Iniciar
            self.thread.start()


#CLASE PARA EXPORTAR LAS TABLAS DE LA BASE DE DATOS A .CSV

class export_list_windows(QDialog):

    def __init__(self):
        super().__init__()
        self.setWindowTitle("Selecciona una opción: ")
        #Space for the list
        list_layout = QVBoxLayout()
        
        #Lista
        self.lista = QListWidget()
        self.lista.addItems(["balance", "balance_p2c", "cell_parame", "recalibration", "soh","q_initial_final", "step_current", "q_sram" ])
        # self.lista.setSelectionMode(QListWidget.SingleSelection) #only one selection

        # self.lista.itemClicked.connect(self.list_to_export)

        list_layout.addWidget(self.lista)


        ##Buttons Accept/ reject
        buttons = QDialogButtonBox(QDialogButtonBox.StandardButton.Ok | QDialogButtonBox.StandardButton.Cancel)
        buttons.accepted.connect(self.accept) #Accept options
        buttons.rejected.connect(self.reject) #Cancel options
        list_layout.addWidget(buttons)

        # #IMPORTANT, Without  this, the windows will not appear
        self.setLayout(list_layout)
        # self.layout_principal(list_layout)


    def obtain_selection(self):
        item = self.lista.currentItem()

        if item:
            
            print(item.text())
            return item.text() 
        else:
            None
        
        # return item.text() if item else None  this is the same  but in only one line



#### PARA LA VENTANA DE CARGA CUANDO SE EJECUTA LA FUNCION DE LEER REPORTS
##Worker para el Update (en segundo plano)
class UpdateWorker(QObject):
    finished = pyqtSignal()
    error = pyqtSignal(str)

    def run_database(self):
        try:
            database = BMS_SQLITE_DATABASE.Acquire()
            database.search_report()
        except Exception as e:
            self.error.emit(str(e))
        finally:
            self.finished.emit()


    def run_graphic(self):
        try:
            graphic_window = Graphics.graphic_bms()
            graphic_window.rutine()
        except Exception as e:
            self.error.emit(str(e))
        finally:
            self.finished.emit()


    def run_table(self, option):
        try:
            print(f"Exporting table {option} to CSV...")
            database = BMS_SQLITE_DATABASE.export_csv()
            database.table_to_csv(option)
            print("Export finished successfully.")
        except Exception as e:
            self.error.emit(str(e))
        finally:
            self.finished.emit()




## VENTANA DE CARGA
class LoadingDialog(QDialog):
    def __init__(self, text="Processing..."):
        super().__init__()
        self.setWindowTitle("Please wait")
        self.setModal(True)
        self.setFixedSize(300, 100)

        layout = QVBoxLayout()
        label = QLabel(text)
        label.setAlignment(Qt.AlignmentFlag.AlignCenter)

        layout.addWidget(label)
        self.setLayout(layout)





# --- Punto de entrada de la aplicación ---
if __name__ == '__main__':
    # 1. Crear la instancia de la aplicación
    app = QApplication(sys.argv)

    # 2. Crear una instancia de nuestra ventana
    ventana = VentanaPrincipal()

    # 3. Mostrar la ventana
    ventana.show()

    # 4. Iniciar el bucle de eventos de la aplicación
    sys.exit(app.exec())



