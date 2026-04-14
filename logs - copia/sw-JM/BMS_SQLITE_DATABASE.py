# -*- coding: utf-8 -*-
"""
Created on Thu July  3 09:12:50 2025

@author: JoseMV (josmv1)
"""

import pandas as pd
import time
from datetime import datetime
import numpy as np
import sqlite3 as sql
import glob 
import matplotlib.pyplot as plt
import shutil #this is for creating a database backup
import sys

## For path absolute
from pathlib import Path


def get_base_path():
    if hasattr(sys, "_MEIPASS"):
        return Path(sys._MEIPASS)
    return Path(__file__).resolve().parent

BASE = get_base_path()

# print('BASE: ',BASE)
# BASE = Path(__file__).resolve()
# ROOT_1 = BASE.parents[1] 
ROOT_2 = BASE.parents[0] 

# print('ROOT_1',ROOT_1) #File path where you can find this code -- example: ROOT_1 C:\Users\josmv1\OneDrive - Cox\Documentos\Programación Python\DataBase_sqlite\NEW_DATABASE_2025\Codes || This when: # BASE = Path(__file__).resolve()  and ROOT_1 = BASE.parents[0] 
# print('ROOT_2',ROOT_2) #File path  origin. -- example: ROOT_2 C:\Users\josmv1\OneDrive - Cox\Documentos\Programación Python\DataBase_sqlite\NEW_DATABASE_2025
# time.sleep(10)

#Global Variables
# dir_report=r"C:\Users\josmv1\OneDrive - Cox\Documentos\Programación Python\DataBase_sqlite\NEW_DATABASE_2025\Logs Moba\\" #r and "" for avoiding the unicodeescape error
dir_report= ROOT_2 / "Logs Moba"
extension_report=".log"


class Acquire():
    def __init__(self):
        print("Acquire Class")
        self.backup_db()

    def search_report(self):
        print('search_report')
        #Variables
        self.name_report_vector=[]
        # self.r_time=[]
        # self.r_hour=[]
        # self.data_correct=[]
        # self.list_report_total=glob.glob(dir_report + "*"+ extension_report) #* is for searching the name report
        self.list_report_total = glob.glob(str(dir_report / f"*{extension_report}"))
        # print( self.list_report_total)
        self.list_report_com15=[]
        self.list_report_com14=[]
        #For data_step_current
        self.last_report=''
        self.not_enter=0
        #FOR draw_soh
        self.soh_time_acu=[]
        self.soh_r_acu=[]
        self.soh_c_acu=[]
        #For draw_c2c_hist
        self.bar_c2c_cellid_inj=np.zeros(24)
        self.bar_c2c_cellid_sink=np.zeros(24)
        self.bar_p2c_cellid_inj=np.zeros(24)



        ###__CONECTION WITH DATA BASE__###
        # self.conn = sql.connect(r"C:\Users\josmv1\OneDrive - Cox\Documentos\Programación Python\DataBase_sqlite\NEW_DATABASE_2025\Codes\\bms_life_extension_2025.db")
        self.conn = sql.connect(ROOT_2  / "Codes" / "bms_life_extension_2025.db")
        self.cursor= self.conn.cursor() #this variable type cursor  allow us to move in Database.
        print('DB activated')




        # COM15 reports Discovering 
        for report in self.list_report_total: #For the report name
            # print('Report: ',report)
            # time.sleep(0.1)
            if '  COM15.log' in report:
                # print('Report: COM15 detected')
                self.list_report_com15.append(report)

            elif '  COM14  Main.log'  in report:
                self.list_report_com14.append(report)
                # print('Report: COM14 detected')

            else:
                pass



        # #For verifying what reports have been read.
        # instruction= f"SELECT Name FROM reports" # It can use LIKE for searching a similar parameter in the database
        # #intruction is a string with sql format |||  #DESC ordered the list in the
        # self.cursor.execute(instruction)
        # report_name_db=self.cursor.fetchall() #fetchall returned all the data selected in the instruction
        # self.conn.commit() #mehtod commit, its makes the changes
        




        #WORKING WITH COM15 REPORTS
        for report in self.list_report_com15: #For the report name
            #Variables that need a reset in each report
            self.r_time=[]
            self.r_hour=[]
            self.data_correct=[]
            self.data_set=0

            #NAME REPORT OBTAIN
            self.name_report=report.split('\\',100)# We put 100 because its a high number that we will return the exactly numbers
            self.name_report=self.name_report[len(self.name_report)-1] # for giving the last value of the split vector obtain
            print('Name Report:', self.name_report)

            #Detecting report in DB
            report_name_db=self.detecting_report(self.name_report,'com15')

            if report_name_db==1: 
                print('Report data in DB')
                continue #Jumping a bucle iterarion.
            else:
                instruction= f"""INSERT INTO  reports (Name) 
                VALUES(?)"""
                self.cursor.execute(instruction,(self.name_report,)) # , para definir una tupla de un solo elemento, necesitas poner una coma, porque si no, Python lo interpreta como un paréntesis normal, no como una tupla.
                self.conn.commit() #mehtod commit, its makes the changes


            #Open report - output time, hour and data (All Vector)
            self.r_time ,self.r_hour, self.data_correct =  self.open_report(report) 


            #Q LOCK variable 
            self.q_lock=0
            self.q_status='Initial'


            #Data DETECTING
            for i in range(len(self.data_correct)):

                if i+1 >= len(self.data_correct):
                    # print('Report do not have more lines') #Protection condition
                    break

                elif 'INFO MONITORING: C2C established successfully;Injected Cell' in self.data_correct[i]:
                    # print('Balance Detecting')
                    self.balance_function(i)

                elif 'INFO MONITORING: P2C established successfully;' in self.data_correct[i]:
                    # print('Balance Detecting')
                    self.balance_p2c_function(i)    

                # elif 'INFO MONITORING: Dataset Ready' in self.data_correct[i]: #For data
                #     print('Dataset found')

                #     self.data_set=1


                elif 'INFO MONITORING: ******RECALIBRATION****' in self.data_correct[i]:
                    # print('Recalibration Detecting')
                    self.recalibration_fuction(i)

                elif 'INFO MONITORING: Update parameters' in self.data_correct[i]:
                    # print('Update Parameters Detecting')
                    self.cell_param_fuction(i)

                # elif 'INFO MATH: Calculated parameters'

                elif 'INFO MONITORING: Obtained new Q !!' in self.data_correct[i]:
                    # print('SOH Detecting')
                    self.soh_function(i)

                # elif 'INFO MONITORING: Q V0 method Parameters' in self.data_correct[i]:
                #     # print('Q V0 method Detecting')
                #     self.qv0_function(i)

                elif 'INFO MONITORING: Write new Q on SRAM' in self.data_correct[i]:
                    # print('Q on SRAM Detecting')
                    self.qsram_function(i)

                else:
                    pass


                #For acquaring the current step data in the COM 14 report.
                if self.data_set==1:
                    self.data_step_current()
                    self.data_set=0
                else:
                    pass

            print('END REPORT')

            #For obtaning the last Q
            if self.q_lock==1:
                self.q_initial_final_send()
            else:
                pass

        print('END ALL REPORTS')



        # print('Drawing graphics')
        # self.draw_soh()
        # self.draw_c2c_bar()
        # self.draw_p2c_bar()
        # self.draw_c2c_p2c_cake()


        #*******************************************************************#
        #WORKING WITH COM14 REPORTS                                         #
        #*******************************************************************#

        print('ALL COM 14 REPORTS')
        for report in self.list_report_com14: #For the report name
   

            #Variables
            r_time=[]
            r_hour=[]
            data_correct=[]
            report_path=''

            time_save=[]
            hour_save=[]
            cell_id_save=[]
            voltage_save=[]
            current_save=[]        


            report_path=report
            report=report.split('\\',100) # Saving the last part of the report path, because this part is its report name.
            report=report[len(report)-1]
            print('Report Com14: ', report)
            # time.sleep(0.5)


            #Detecting report in DB
            report_name_db=self.detecting_report(report,'com14')

            if report_name_db==1: 
                print('Report data in DB')
                continue #Jumping a bucle iterarion.
            else:
                instruction= f"""INSERT INTO reports_stepcurrent(Name) 
                VALUES(?)"""
                self.cursor.execute(instruction,(report,)) # , para definir una tupla de un solo elemento, necesitas poner una coma, porque si no, Python lo interpreta como un paréntesis normal, no como una tupla.
                self.conn.commit() #mehtod commit, its makes the changes




            r_time, r_hour , data_correct = self.open_report(report_path) #OPEN COM14 REPORTS FOR SEARCHING DATA

            for i in range(len(data_correct)):
                # print('Com14 for data')
                if 'Cell_Id;Voltage(mV);Current(mA)' in data_correct[i-1]:
                    # print('Finded - ', data_correct[i-1])
                    # time.sleep(2)
                    lock=0
                    count=0
                    while lock==0:
                        if  i+count > len (data_correct) -1:
                            lock=1

                        elif 'INFO MAIN: ' in data_correct[i+count]:
                            lock=1
                            # time.sleep(0.5)
                        else:
                            

                            # print('time: ', r_time[i+count])
                            # print('Hour_ ',r_hour[i+count])
                            data_manage=data_correct[i+count]
                            data_manage=data_manage.replace(' ','')
                            data_manage=data_manage.split(';',3)
                            # print('data_manage: ',data_manage)




                            #Saving data:
                            # time_save[int(data_manage[0])-1].append(r_time[i+count]) #time_save[cell Value -1 (The first element in a vector is the 0 position, so the cell count must start at 0.))]
                            # hour_save[int(data_manage[0])-1].append(r_hour[i+count])
                            # cell_id_save[int(data_manage[0])-1].append(data_manage[0])
                            # voltage_save[int(data_manage[0])-1].append(data_manage[1])
                            # current_save[int(data_manage[0])-1].append(data_manage[2])


                            time_save.append(r_time[i+count])
                            hour_save.append(r_hour[i+count])
                            cell_id_save.append(data_manage[0])
                            voltage_save.append(data_manage[1])
                            current_save.append(data_manage[2])


                            count=count+1

                            # print('time vector: ', time_save)
                            # print('Hour vector: ', hour_save)
                            # print('voltage vector: ', voltage_save)
                            # print('current vector: ', current_save)

            
                else:
                    pass


            data_step=[time_save,hour_save,cell_id_save,voltage_save,current_save]

            data_step=list(zip(*data_step))
            #creamos una lista/tupla donde se reordenan los datos de forma que los vectores se reordenan en lugar de filas 
            # en columnas, para que todos los elementos de los vectores coincidan en posicion, es decir, el elemento 0 del
            #primer vector coincide en la misma fila que el elemento o del segundo vector, y asi sucesivamente.

            #############################################################
            #                                                           #
            #               INSERT DATA IN DATABASE                     #
            #                                                           #
            #############################################################


            instruction= f"""INSERT INTO  step_current(Date,Hour,Cell_ID,Voltage_mV,Current_mA)
            VALUES(?, ?, ?, ?, ?)"""
            

            # data_balance_db=list(zip(*data_balance_db))#Importante, lo que hacemos aquí es:
            #creamos una lista/tupla donde se reordenan los datos de forma que los vectores se reordenan en lugar de filas 
            # en columnas, para que todos los elementos de los vectores coincidan en posicion, es decir, el elemento 0 del
            #primer vector coincide en la misma fila que el elemento o del segundo vector, y asi sucesivamente.

            self.cursor.executemany(instruction,data_step) #
            # Usa execute() si es una sola fila (con una tupla).
            # Usa executemany() si tienes múltiples filas (una lista de tuplas).
            #executemany, allow us to  execute several instruction in the same time \\ self.cursor.executemany(instruction,data_balance_db
            self.conn.commit() #mehtod commit, its makes the changes

            print('com14 data saving')
            print('End com 14 Report')

        print('END COM 14 REPORTS')





    def detecting_report(self,report,com):
        

        if com=='com15':
            instruction= f"SELECT 1 FROM reports WHERE Name = ? " # It can use LIKE for searching a similar parameter in the database
            #intruction is a string with sql format |||  #DESC ordered the list in the
        elif com=='com14':
            instruction= f"SELECT 1 FROM reports_stepcurrent WHERE Name = ? " # It can use LIKE for searching a similar parameter in the database
            #intruction is a string with sql format |||  #DESC ordered the list in the
        
        else:
            return 1
        

        self.cursor.execute(instruction,(report,))
        report_found=self.cursor.fetchone() #fetchall returned all the data selected in the instruction

        # print('report_found: ',report_found)

        if report_found == None:
            return 0 #The report is not in the DB
        else:
            return 1


    def open_report(self,report):
        #variables
        line=''
        r_time=[]
        r_hour=[]
        data_correct=[]
        #OPEN REPORT
        # print('Open report')
        file=open(report,'r')
        file_read=file.read()
        file.close()

        for i in range(len(file_read)): #For deleting the header
            #print(file_read[i])
            #time.sleep(0.1)
            if file_read[i] == '[':
                file_read=file_read[i:]
                break
            else:
                pass


        # print('DataTRANSFORMATION')
        #DataTRANSFORMATION IN A LINE
        for element in range(len(file_read)): #For working with a  usable content 
            
            if file_read[element]!='\n':
                line=line+file_read[element]

            elif file_read[element]=='\n':
                if file_read[element+1]=='[':
                    line=line + ' \n'
                    
                    #TIMESTAMP and DATA preparation
                    r_data=line.split(' ',2)
                    #print('data_split: ',r_data)
                    r_time.append(r_data[0].replace('[',''))
                    #print('Time: ',self.r_time)
                    r_hour.append(r_data[1].replace(']',''))
                    #print('Hour: ', self.r_hour)
                    data_correct.append(r_data[2])
                    #print('data: ', self.data_correct)                        
                    #time.sleep(1)
                    
                    #print('Line: ',line)


                    line=''
                else:
                    pass


            else:
                pass


        # print('END open REPORT')
        return r_time, r_hour , data_correct

    def time_report(self):
        print('time_report')
        #Variables

    def balance_function(self,line):
        # print('Balance Function')
        #Variables

        i_pack=0
        balancing_status=0
        hour_balancing=0
        vtotal=0
        new_balance_data=[]




        balance_line=self.data_correct[line]
        # print('Balance_line: ',balance_line)
        balance_line=balance_line.replace('INFO MONITORING: C2C established successfully;Injected ','' )
        balance_line=balance_line.split(';',10) # debe ser siempre 8 pero para detectar errores he puesto 10, si aparecen 10, es que la linea tiene un error
        
        # Line Example -> [' Cell ID', ' 4', ' Voltage (mV)', '  4065.333', 'Sinked Cell ID', ' 8', ' Voltage (mV)', '  4073.399 \n']
        # print(balance_line)
        #balance_info=['0.- Time', '1.- Hour','2.- cell_id_inj','3.- V injected cell','4.-Cell_id_sink','5.-V Sinked cell']
        if len( balance_line) < 8 :     #For DATA ERROR in MOBA LOG
            # print('Data Error found in the balance_function', 'Report Name: ', self.name_report, 'Date: ',self.r_time[line+1],self.r_hour[line+1], 'Line: ', balance_line)
            pass

        elif len(balance_line)> 8:
            pass 
            # time.sleep(2)
        else:
            
            
            
            self.balance=[self.r_time[line+1],self.r_hour[line+1],balance_line[1],balance_line[3],balance_line[5],balance_line[7].replace(' \n','') ]#Time, hour, cell_id_inj, v_inj, cell_id_sink, v_sink.

            # print('Cell id inj: ',balance_line[1] )   #balance_line[1] = 2.- cell_id_inj
            # print('  self.hist_c2c_cellid_inj LAST:  ', self.bar_c2c_cellid_inj[int(balance_line[1])-1] )  
            # self.bar_c2c_cellid_inj[int(balance_line[1])-1]=  self.bar_c2c_cellid_inj[int(balance_line[1])-1] +1   
            # print('  self.hist_c2c_cellid_inj NEW:  ', self.bar_c2c_cellid_inj[int(balance_line[1])-1] )                      #balance_line[1] = 2.- cell_id_inj 
            # print('ALL POSITION INJ:', self.bar_c2c_cellid_inj)

            # print('Cell id SINK: ',balance_line[5] )   
            # print(' self.hist_c2c_cellid_sink LAST:  ',  self.bar_c2c_cellid_sink[int(balance_line[5])-1] )  
            # self.bar_c2c_cellid_sink[int(balance_line[5])-1]=   self.bar_c2c_cellid_sink[int(balance_line[5])-1] +1   
            # print('   self.hist_c2c_cellid_sink NEW:  ',  self.bar_c2c_cellid_sink[int(balance_line[5])-1] )                      
            # print('ALL POSITION SINK:', self.bar_c2c_cellid_sink )

            v_sink=float(balance_line[3])
            v_inj=float(balance_line[7].replace(' \n',''))

            lock=0
            n=0
            while lock==0:



                if 'alancing' in self.data_correct[line+n]:

                    if 'IPack' in  self.data_correct[line+n]:
                        balancing_status='Balancing process stopped due to IPack'
                        #For Data correct in IPACK
                        i_pack=self.data_correct[line+n]
                        i_pack=i_pack.replace('WARN MONITORING: Balancing process stopped due to IPack ','')


                    else:
                        balancing_status=self.data_correct[line+n]
                        i_pack=0
                    

                    hour_balancing=self.r_hour[line+n]
                    vtotal=v_sink-v_inj
                    lock=1

                else:
                    pass

                n=n+1

                if n + line >= len(self.data_correct):
                    lock=1
                else:
                    pass




            # print('Vtotal: ',vtotal,'hour_balancing: ',hour_balancing,'balancing_status: ', balancing_status,'Ipack: ',i_pack)
            # time.sleep(5)

            new_balance_data=[vtotal,hour_balancing,balancing_status,i_pack]
            self.balance= self.balance + new_balance_data
                




            # V_sink-V_inj_mV    REAL,
            # Hour_balancing  REAL,
            # Balacing_status TEXT,
            # I_PACK_A        REAL  


        #############################################################
        #                                                           #
        #               INSERT DATA IN DATABASE                     #
        #                                                           #
        #############################################################


        instruction= f"""INSERT INTO  balance (Date,Hour,Cell_id_inj,V_injected_mV,Cell_id_sink,V_Sinked_mV,V_sink_sub_V_inj_mV,Hour_balancing,Balacing_status,I_PACK_mA ) 
        VALUES(?, ?, ?, ?, ?, ?,?,?,?,?)"""
         

        # data_balance_db=list(zip(*data_balance_db))#Importante, lo que hacemos aquí es:
        #creamos una lista/tupla donde se reordenan los datos de forma que los vectores se reordenan en lugar de filas 
        # en columnas, para que todos los elementos de los vectores coincidan en posicion, es decir, el elemento 0 del
        #primer vector coincide en la misma fila que el elemento o del segundo vector, y asi sucesivamente.

        self.cursor.execute(instruction,self.balance) #
        # Usa execute() si es una sola fila (con una tupla).
        # Usa executemany() si tienes múltiples filas (una lista de tuplas).
        #executemany, allow us to  execute several instruction in the same time \\ self.cursor.executemany(instruction,data_balance_db
        self.conn.commit() #mehtod commit, its makes the changes

        
    def balance_p2c_function(self,line):

        #Variables
        hour_balancing=0
        balancing_status=0
        i_pack=0


        balance_line=self.data_correct[line]
        #print('Balance_line: ',balance_line)
        balance_line=balance_line.replace('INFO MONITORING: P2C established successfully;','' )
        balance_line=balance_line.split(';',4)
        # print(balance_line)
        # time.sleep(9)
        # Line Example -> [' Cell ID', ' 4', ' Voltage (mV)', '  4065.333', 'Sinked Cell ID', ' 8', ' Voltage (mV)', '  4073.399 \n']
        #print(balance_line)
        #balance_info=['0.- Time', '1.- Hour','2.- cell_id_inj','3.- V injected cell','4.-Cell_id_sink','5.-V Sinked cell']
        if len( balance_line) < 4 :     #For DATA ERROR in MOBA LOG
            # print('Data Error found in the balance_function', 'Report Name: ', self.name_report, 'Date: ',self.r_time[line+1],self.r_hour[line+1], 'Line: ', balance_line)
            pass
            # time.sleep(2)
        else:

            self.balance_p2c=[self.r_time[line+1],self.r_hour[line+1],balance_line[1],balance_line[3].replace(' \n','') ]#Time, hour, cell_id_inj, v_inj

            # self.bar_p2c_cellid_inj[int(balance_line[1])-1]=  self.bar_c2c_cellid_inj[int(balance_line[1])-1] +1   




            # Hour_balancing  REAL,
            # Balacing_status TEXT,
            # I_PACK_mA       REAL    



            lock=0
            n=0
            while lock==0:
                if 'alancing' in self.data_correct[line+n]:

                    if 'IPack' in  self.data_correct[line+n]:
                        balancing_status='Balancing process stopped due to IPack'
                        #For Data correct in IPACK
                        i_pack=self.data_correct[line+n]
                        i_pack=i_pack.replace('WARN MONITORING: Balancing process stopped due to IPack ','')


                    else:
                        balancing_status=self.data_correct[line+n]
                        i_pack=0

                    hour_balancing=self.r_hour[line+n]
                    lock=1

                else:
                    pass

                n=n+1

                if n + line >= len(self.data_correct):
                    lock=1
                else:
                    pass


        new_balance_data=[hour_balancing,balancing_status,i_pack]
        self.balance_p2c= self.balance_p2c + new_balance_data
        #############################################################
        #                                                           #
        #               INSERT DATA IN DATABASE                     #
        #                                                           #
        #############################################################


        instruction= f"""INSERT INTO  balance_p2c (Date,Hour,Cell_id_inj,V_injected_mV,Hour_balancing,Balacing_status,I_PACK_mA  ) 
        VALUES(?, ?, ?, ?,?,?,?)"""
         

        # data_balance_db=list(zip(*data_balance_db))#Importante, lo que hacemos aquí es:
        #creamos una lista/tupla donde se reordenan los datos de forma que los vectores se reordenan en lugar de filas 
        # en columnas, para que todos los elementos de los vectores coincidan en posicion, es decir, el elemento 0 del
        #primer vector coincide en la misma fila que el elemento o del segundo vector, y asi sucesivamente.

        self.cursor.execute(instruction,self.balance_p2c) #
        # Usa execute() si es una sola fila (con una tupla).
        # Usa executemany() si tienes múltiples filas (una lista de tuplas).
        #executemany, allow us to  execute several instruction in the same time \\ self.cursor.executemany(instruction,data_balance_db
        self.conn.commit() #mehtod commit, its makes the changes


        
        #print('Balance Data: ', self.balance)
        # print('Balance Function END')
    
    def cell_param_fuction(self,line):
        # print('Cell param Function')
        #Variables
        cell_p_line=self.data_correct[line+1]
        # Cell_Id; 24 ;Raw cell R0 (mOhm);  69.330;Filtered cell R0 (mOhm);  63.465;Raw cell R (mOhm);  23.920;Filtered cell R  (mOhm);  34.114;Raw cell C (mF); 483.333;Filtered cell C (mF);  369.235;Raw cell SOH R (%);  62.937;R_BOL (mOhm); 79.828;Filtered cell SOH R (%);  66.267;New Battery SOH R (%);  62.958;New Battery SOH C (%);  93.660
        # print('cell_p_line: ', cell_p_line)
        cell_p_line=cell_p_line.split(';',24) 
        # Line Example -> [' Cell_Id', ' 3 ', 'Raw cell R0 (mOhm)', '  66.889', 'Filtered cell R0 (mOhm)', '  66.567', 'Raw cell R (mOhm)', '  36.299', 'Filtered cell R  (mOhm)', '  31.974', 'Raw cell C (mF)', ' 183.333', 'Filtered cell C (mF)', '  360.231', 'Raw cell SOH R (%)', '  72.074', 'R_BOL (mOhm)', ' 84.400', 'Filtered cell SOH R (%)', '  76.824', 'New Battery SOH R (%)', '  69.305', 'New Battery SOH C (%)', '  93.782 \n']
        if len( cell_p_line) < 24 :     #For DATA ERROR in MOBA LOG
            # print('Data Error found in the cell_param_fuction', 'Report Name: ', self.name_report, 'Date: ',self.r_time[line+1],self.r_hour[line+1], 'Line: ', cell_p_line)
            # time.sleep(2)
            pass
        else:         
        # print(cell_p_line)
        # cell_p_info=['0.- Time', '1.- Hour','2.- Cell_Id', '3.- Raw cell R0 (mOhm)', '4.- Filtered cell R0 (mOhm)', '5.- Raw cell R (mOhm)', ' 6.- Filtered cell R  (mOhm)', ' 7.- Raw cell C (mF)',
                    #   ' 8.- Filtered cell C (mF)', '  9.- Raw cell SOH R (%)', ' 10.- R_BOL (mOhm)', ' 11.- Filtered cell SOH R (%)', '  12-. New Battery SOH R (%)','  13.- New Battery SOH C (%)']
            self.cell_p=[self.r_time[line+1],self.r_hour[line+1],cell_p_line[1],cell_p_line[3],cell_p_line[5],cell_p_line[7],cell_p_line[9],cell_p_line[11],cell_p_line[13],cell_p_line[15],cell_p_line[17],cell_p_line[19],cell_p_line[21],cell_p_line[23].replace(' \n','') ]
        # print(' cell_p Data: ',self.r_time[line+1],self.r_hour[line+1],self. cell_p)

        
            #FOR DRAWING SOH
            cell_p_line[21]=cell_p_line[21].replace(' ','')
            cell_p_line[23]= cell_p_line[23].replace(' \n','')
            cell_p_line[23]= cell_p_line[23].replace(' ','')

            if len(cell_p_line[21]) >6 or len(cell_p_line[23]) >6:
                # print('error data: ',cell_p_line[21] ,cell_p_line[23] )
                # time.sleep(5)
                pass

            else:
                cell_p_line[21]=float(cell_p_line[21])
                cell_p_line[23]=float(cell_p_line[23])
                # print(cell_p_line[21], type(cell_p_line[21]))
                # print(cell_p_line[23], type(cell_p_line[23]))
                # time.sleep(5)
                # print(self.r_time[line+1]+' '+ self.r_hour[line+1])
                date=self.r_time[line+1]+' '+ self.r_hour[line+1]
                # print('Date: ', date)
                date_conversion=datetime.strptime(date,'%Y-%m-%d %H:%M:%S')
                # print('Date_conversion: ',date_conversion)
                # time.sleep(5)

                if  date_conversion in self.soh_time_acu:
                    print('Dato registred')
                    # time.sleep(2)
                else:
                    self.soh_time_acu.append(date_conversion)
                    self.soh_r_acu.append(cell_p_line[21])
                    self.soh_c_acu.append(cell_p_line[23])

                # print('Time: ', len(self.soh_time_acu))
                # print(' self.soh_r_acu: ', len(self.soh_r_acu))
                # print(' self.soh_c_acu: ', len(self.soh_c_acu))                
                # time.sleep(10)



        # print('Cell Param / Update parameters Function END')
        # print('Data: ',
        # 'time: ', self.soh_time_acu,
        # 'soh_r_acu: ', self.soh_r_acu,
        # 'soh_c_acu: ', self.soh_c_acu
        # )
        # time.sleep(0.1)

        # time.sleep(10)


        
        #############################################################
        #                                                           #
        #               INSERT DATA IN DATABASE                     #
        #                                                           #
        #############################################################


        instruction= f"""INSERT INTO  cell_parame(Date,Hour,Cell_ID,Raw_Cell_R0_mOhm,Filtered_Cell_R0_mOhm,Raw_Cell_R_mOhm,Filtered_Cell_R_mOhm,Raw_Cell_C_mF,Filtered_Cell_C_mF,Raw_Cell_SOH_R_percent ,RBOL,Filtered_Cell_SOH_R_percent,New_Battery_SOH_R_percent,New_Battery_SOH_C_percent)
        VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?,?, ?, ?, ?)"""
         

        # data_balance_db=list(zip(*data_balance_db))#Importante, lo que hacemos aquí es:
        #creamos una lista/tupla donde se reordenan los datos de forma que los vectores se reordenan en lugar de filas 
        # en columnas, para que todos los elementos de los vectores coincidan en posicion, es decir, el elemento 0 del
        #primer vector coincide en la misma fila que el elemento o del segundo vector, y asi sucesivamente.

        self.cursor.execute(instruction,self.cell_p) #
        # Usa execute() si es una sola fila (con una tupla).
        # Usa executemany() si tienes múltiples filas (una lista de tuplas).
        #executemany, allow us to  execute several instruction in the same time \\ self.cursor.executemany(instruction,data_balance_db
        self.conn.commit() #mehtod commit, its makes the changes

    def recalibration_fuction(self,line):
        # print('Recalibration Function')
        #Variables
        recal_line=self.data_correct[line+1]
        # print('recal_line: ',self.r_time[line],self.r_hour[line], recal_line) #Cell_Id; 1;V_Cell(mV);  4006.599;Vt_Estim(mV);  4180.094;Recalibrated_SOC(%); 82.788;Initial_SOC(%); 98.973
        recal_line=recal_line.split(';',10)
        # Line Example -> [' Cell_Id', ' 1', 'V_Cell(mV)', '  4067.266', 'Vt_Estim(mV)', '  4067.350', 'Recalibrated_SOC(%)', ' 87.720', 'Initial_SOC(%)', ' 87.639 \n']
        # print(recal_line)
        # recal_info=['0.- Time', '1.- Hour','2.- cell_id','3.- V_Cell(mV)','4.-Vt_Estim(mV)','5.-Recalibrated_SOC(%)','6.-Initial_SOC(%)']
        if len(recal_line) < 10 :     #For DATA ERROR in MOBA LOG
            # print('Data Error found in the recalibration_fuction', 'Report Name: ', self.name_report, 'Date: ',self.r_time[line+1],self.r_hour[line+1], 'Line: ', recal_line)
            # time.sleep(2)
            pass
        else:        
            self.recal=[self.r_time[line+1],self.r_hour[line+1],recal_line[1],recal_line[3],recal_line[5],recal_line[7],recal_line[9].replace(' \n','') ]
        # print('recal Data: ', self.recal)
        # print('Recalibration Function END')




        #############################################################
        #                                                           #
        #               INSERT DATA IN DATABASE                     #
        #                                                           #
        #############################################################


        instruction= f"""INSERT INTO  recalibration( Date, Hour,Cell_ID, V_Cell_mV, Vt_Estim_mV,Recalibrated_SOC_percent,Initial_SOC_percent)
        VALUES(?, ?, ?, ?, ?, ?, ?)"""
         

        # data_balance_db=list(zip(*data_balance_db))#Importante, lo que hacemos aquí es:
        #creamos una lista/tupla donde se reordenan los datos de forma que los vectores se reordenan en lugar de filas 
        # en columnas, para que todos los elementos de los vectores coincidan en posicion, es decir, el elemento 0 del
        #primer vector coincide en la misma fila que el elemento o del segundo vector, y asi sucesivamente.

        self.cursor.execute(instruction,self.recal) #
        # Usa execute() si es una sola fila (con una tupla).
        # Usa executemany() si tienes múltiples filas (una lista de tuplas).
        #executemany, allow us to  execute several instruction in the same time \\ self.cursor.executemany(instruction,data_balance_db
        self.conn.commit() #mehtod commit, its makes the changes        


    def soh_function(self,line):
        line_q=line
        # print('SOH Function')
        #Cell Id; 1; Q BOL (C); 8710.495;Calculated (Raw) Q (C); 8028.620;Filtered Q (C); 8075.012;Initial SOC (%);  81.242;Final SOC (%);  78.159;Counted Coulombs; -247.501;Calculated (Raw) SOH_C (%);  92.171;Filtered SOH_C (%);  92.704
        soh_line=self.data_correct[line+1]
        # print('soh_line: ', soh_line)
        soh_line=soh_line.split(';',18) 
        # Line Example -> [' Cell Id', ' 1', ' Q BOL (C)', ' 8689.759', 'Calculated (Raw) Q (C)', ' 8249.477', 'Filtered Q (C)', ' 8217.608', 'Initial SOC (%)', '  76.382', 'Final SOC (%)', '  73.376', 'Counted Coulombs', ' -247.964', 'Calculated (Raw) SOH_C (%)', '  94.933', 'Filtered SOH_C (%)', '  94.566 \n']
        # print(soh_line)
        if len(soh_line) < 18 :     #For DATA ERROR in MOBA LOG
            # print('Data Error found in the soh_function', 'Report Name: ', self.name_report, 'Date: ',self.r_time[line+1],self.r_hour[line+1], 'Line: ', soh_line)
            # time.sleep(2)
            pass
        else:
            # soh_info=['0.- Time', '1.- Hour','2.- cell_id','3.-Q BOL (C)','4.-Calculated (Raw) Q (C)','5.-Filtered Q (C)','6.-Initial_SOC(%)','7.-Final SOC (%)','8.-Counted Coulombs','9.-Calculated (Raw) SOH_C (%)','10.-Filtered SOH_C (%)']
            self.soh=[self.r_time[line+1],self.r_hour[line+1],soh_line[1],soh_line[3],soh_line[5],soh_line[7],soh_line[9],soh_line[11],soh_line[13],soh_line[15],soh_line[17].replace(' \n','') ]
            # print('SOH Data: ', self.soh)
        # print('SOH Function END')
        # time.sleep(10)

    
    
        #############################################################
        #                                                           #
        #               Q V0 method Parameters                      #
        #                                                           #
        #############################################################
            find=0
            while find==0:
                line=line+1
                if 'INFO MONITORING: Q V0 method Parameters' in self.data_correct[line]:
                    # print('Q V0 method Detecting')
                    self.qv0_function(line)
                    find=1
                else:
                    pass
                
            
            self.soh=self.soh + self.qv  #self.qv=['3.- Measured V (mV)','4.- Estimated Vt  (mV)','5.- Calculated VOC  (mV)','6.- Calculated (Raw) Q (C)','7.- Initial V0 (mV)', '8.- Final Estimated V0  (mV)']

            #ERROR Protection
            if len(self.soh) != 17:
                return
            else:
                pass


            # print('soh complete: ', self.soh)
            # print('Time: ', self.soh[0],'|| Hour: ', self.soh[1], '|| Cell_ID: ', self.soh[2], '|| Final_SOC: ', self.soh[7], '|| Voltage: ', self.soh[11] )

            # time.sleep(20)

        #############################################################
        #                                                           #
        #               INSERT DATA IN DATABASE                     #
        #                                                           #
        #############################################################


        instruction= f"""INSERT INTO soh(Date, Hour, Cell_ID, Q_BOL_C, Calculated_Raw_Q_C, Filtered_Q_C, Initial_SOC_percent, Final_SOC_percent,
        Counted_Coulombs, Calculated_Raw_SOH_C_percent, Filtered_SOH_C_percent,
        Measured_V_mV, Estimated_Vt_mV, Calculated_VOC_mV, Calculated_Raw_Q_C_V0, Initial_V0_mV, Final_Estimated_V0_mV )
        VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"""
         

        # data_balance_db=list(zip(*data_balance_db))#Importante, lo que hacemos aquí es:
        #creamos una lista/tupla donde se reordenan los datos de forma que los vectores se reordenan en lugar de filas 
        # en columnas, para que todos los elementos de los vectores coincidan en posicion, es decir, el elemento 0 del
        #primer vector coincide en la misma fila que el elemento o del segundo vector, y asi sucesivamente.

        self.cursor.execute(instruction,self.soh) #
        # Usa execute() si es una sola fila (con una tupla).
        # Usa executemany() si tienes múltiples filas (una lista de tuplas).
        #executemany, allow us to  execute several instruction in the same time \\ self.cursor.executemany(instruction,data_balance_db
        self.conn.commit() #mehtod commit, its makes the changes 

        #############################################################
        #                                                           #
        #               FOR Q                                       #
        #                                                           #
        #############################################################
        self.q_initial_final(line_q)


    def q_initial_final(self,line):
        #############################################################
        #                                                           #
        #               FOR Q                                       #
        #                                                           #
        #############################################################

        q_hour=self.r_hour[line]
        q_date=self.r_time[line]
        q_message=self.data_correct[line]
        

        if self.q_lock==0: #only Start
            self.q_parameter=[q_date,q_hour,q_message,'Initial']
            self.q_lock=1
            self.q_initial_final_send()
        else:
            self.q_parameter=[q_date,q_hour,q_message,'Final']


    def q_initial_final_send(self):
        instruction= f"""INSERT INTO q_initial_final(Date, Hour, Q, Status)
        VALUES(?, ?, ?, ?)"""
        self.cursor.execute(instruction,self.q_parameter)
        self.conn.commit()


    def qv0_function(self,line):
        # print('Q V0 Function')

        ##Protection Error
        if line+1>=len(self.data_correct):
            return
        else:
            qv_line=self.data_correct[line+1]
            # Cell Id; 2; Measured V (mV); 4049.133;Estimated Vt  (mV); 4056.253;Calculated VOC  (mV); 3930.168;Calculated (Raw) Q (C); 1685.479;Initial V0 (mV); 3806.486;Final Estimated V0  (mV); 3923.048
            # print('qv_line: ', qv_line)
            qv_line=qv_line.split(';',14)
            # print('LEN: ',len(qv_line))

            if len(qv_line) < 14 :     #For DATA ERROR in MOBA LOG
                # print('Data Error found in the qv0_function', 'Report Name: ', self.name_report, 'Date: ',self.r_time[line+1],self.r_hour[line+1], 'Line: ', qv_line)
                # time.sleep(2)
                self.qv=[]
            else:
                # Line Example ->[' Cell Id', ' 19', ' Measured V (mV)', ' 3725.399', 'Estimated Vt  (mV)', ' 3801.285', 'Calculated VOC  (mV)', ' 3957.524', 'Calculated (Raw) Q (C)', ' 4259.168', 'Initial V0 (mV)', ' 3916.033', 'Final Estimated V0  (mV)', ' 3881.639 \n']
                # print(qv_line)
                # qv_info=['0.- Time', '1.- Hour','2.- cell_id','3.- Measured V (mV)','4.- Estimated Vt  (mV)','5.- Calculated VOC  (mV)','6.- Calculated (Raw) Q (C)','7.- Initial V0 (mV)', '8.- Final Estimated V0  (mV)']
                # self.qv=[self.r_time[line+1],self.r_hour[line+1],qv_line[1],qv_line[3],qv_line[5],qv_line[7],qv_line[9],qv_line[11],qv_line[13].replace(' \n','')] #Data with time
                
                self.qv=[qv_line[3],qv_line[5],qv_line[7],qv_line[9],qv_line[11],qv_line[13].replace(' \n','')] #Data without time

                # print('Q V0 Data: ',self.r_time[line+1],self.r_hour[line+1], self.qv)
            # print('Q V0 Function END')
                # time.sleep(10)

    def qsram_function(self,line):
        # print('Q SRAM Function')

        # self.qsram_id=[]
        # self.qsram_q=[]
        count=1

        #Protection LINE
        if line +1 >= len(self.r_hour):
            return
        else:
            pass
        
        

        while self.r_hour[line]==self.r_hour[line+count]:
            qsram_line=self.data_correct[line+count]
            #Cell ID; 1; Q; 8251 
            # print(' qsram_line: ',  qsram_line)
            qsram_line=qsram_line.split(';',4)
            # Line Example ->[' Cell ID', ' 1', ' Q', ' 8217  \n']
            # print(qsram_line)
            #qsram_info=['0.- Time', '1.- Hour','3.- Cell ID','4.- Q']
            if len(qsram_line) < 4 :     #For DATA ERROR in MOBA LOG
                # print('Data Error found in the qsram_function', 'Report Name: ', self.name_report, 'Date: ',self.r_time[line+count],self.r_hour[line+count], 'Line: ', qsram_line)
                pass
                # time.sleep(2)
            else:
                self.qsram=[self.r_time[line+1],self.r_hour[line+1], qsram_line[1], qsram_line[3].replace(' \n','')]
            # print('Q SRAM Data: ', self.qsram)
            # time.sleep(0.1)
        # time.sleep(5)
        # print('Q SRAM Function END')
        #Hay que abrir y cerrar la base de datos de forma continua para que introduzca los datos


                #############################################################
                #                                                           #
                #               INSERT DATA IN DATABASE                     #
                #                                                           #
                #############################################################


                instruction= f"""INSERT INTO q_sram(Date,Hour,Cell_ID,Q)
                VALUES(?, ?, ?, ?)"""
                

                # data_balance_db=list(zip(*data_balance_db))#Importante, lo que hacemos aquí es:
                #creamos una lista/tupla donde se reordenan los datos de forma que los vectores se reordenan en lugar de filas 
                # en columnas, para que todos los elementos de los vectores coincidan en posicion, es decir, el elemento 0 del
                #primer vector coincide en la misma fila que el elemento o del segundo vector, y asi sucesivamente.

                self.cursor.execute(instruction,self.qsram) #
                # Usa execute() si es una sola fila (con una tupla).
                # Usa executemany() si tienes múltiples filas (una lista de tuplas).
                #executemany, allow us to  execute several instruction in the same time \\ self.cursor.executemany(instruction,data_balance_db
                self.conn.commit() #mehtod commit, its makes the changes       


            #SECURITY CONTROL || protection LINE
            count=count+1
            if count+line >= len(self.r_hour):
                return
            else:
                pass


    def backup_db(self):
        print('DataBase Backup')
        # db_original=r"C:\Users\josmv1\OneDrive - Cox\Documentos\Programación Python\DataBase_sqlite\NEW_DATABASE_2025\Codes\\bms_life_extension_2025.db" #original path
        # db_backup=r"C:\Users\josmv1\OneDrive - Cox\Documentos\Programación Python\DataBase_sqlite\NEW_DATABASE_2025\Backup\\bms_life_extension_2025_backup.db" #saving path
        db_original=ROOT_2 / "Codes" / "bms_life_extension_2025.db" #original path
        db_backup=ROOT_2  /"Backup" / "bms_life_extension_2025_backup.db" #saving path

        shutil.copyfile(db_original,db_backup) # copy file

    # def data_step_current(self):

    #     print('data_step_current')        

    #     #Variables
    #     r_time=[]
    #     r_hour=[]
    #     data_correct=[]
    #     report_path=''

    #     # time_save= [[] for i in range(24)]
    #     # hour_save=[[] for i in range(24)]
    #     # cell_id_save=[[] for i in range(24)]
    #     # voltage_save=[[] for i in range(24)]
    #     # current_save=[[] for i in range(24)]


    #     time_save=[]
    #     hour_save=[]
    #     cell_id_save=[]
    #     voltage_save=[]
    #     current_save=[]        

    #     # time_line=self.r_time[line]
    #     # hour_line=self.r_hour[line]
    #     # print('time_line and hour_line: ',time_line ,' ',hour_line)



    #     name_report_15=self.name_report
    #     name_report_15=name_report_15.replace('  COM15.log','')
    #     name_report_15=name_report_15.replace('[com COM15]  ','')   #For obtaining the date of its name



    #     for report in self.list_report_com14: #For the report name
    #         report_path=report
    #         report=report.split('\\',100) # Saving the last part of the report path, because this part is its report name.
    #         report=report[len(report)-1]
    #         # print('Report Com15: ',  name_report_15,' Report Com14: ', report)
    #         # time.sleep(0.5)

    #         print('Current Com14 name :', report)
    #         print('name_report_15: ', name_report_15)
    #         time.sleep()
    #         if  name_report_15 in report:
    #             # print('Equal reports -> Report Com15: ', name_report_15,' Report Com14: ', report)
    #             # time.sleep(1)

    #             r_time, r_hour , data_correct = self.open_report(report_path) #OPEN COM14 REPORTS FOR SEARCHING DATA

    #             for i in range(len(data_correct)):
    #                 print('Com14 for data')
    #                 if 'Cell_Id;Voltage(mV);Current(mA)' in data_correct[i-1]:
    #                     # print('Finded - ', data_correct[i-1])
    #                     # time.sleep(2)
    #                     lock=0
    #                     count=0
    #                     while lock==0:
                            
    #                         if 'INFO MAIN: ' in data_correct[i+count]:
    #                             lock=1
    #                             # time.sleep(0.5)
    #                         else:
                                

    #                             # print('time: ', r_time[i+count])
    #                             # print('Hour_ ',r_hour[i+count])
    #                             data_manage=data_correct[i+count]
    #                             data_manage=data_manage.replace(' ','')
    #                             data_manage=data_manage.split(';',3)
    #                             # print('data_manage: ',data_manage)




    #                             #Saving data:
    #                             # time_save[int(data_manage[0])-1].append(r_time[i+count]) #time_save[cell Value -1 (The first element in a vector is the 0 position, so the cell count must start at 0.))]
    #                             # hour_save[int(data_manage[0])-1].append(r_hour[i+count])
    #                             # cell_id_save[int(data_manage[0])-1].append(data_manage[0])
    #                             # voltage_save[int(data_manage[0])-1].append(data_manage[1])
    #                             # current_save[int(data_manage[0])-1].append(data_manage[2])


    #                             time_save.append(r_time[i+count])
    #                             hour_save.append(r_hour[i+count])
    #                             cell_id_save.append(data_manage[0])
    #                             voltage_save.append(data_manage[1])
    #                             current_save.append(data_manage[2])


    #                             count=count+1

    #                             # print('time vector: ', time_save)
    #                             # print('Hour vector: ', hour_save)
    #                             # print('voltage vector: ', voltage_save)
    #                             # print('current vector: ', current_save)

                
    #                 else:
    #                     pass


    #             data_step=[time_save,hour_save,cell_id_save,voltage_save,current_save]

    #             data_step=list(zip(*data_step))
    #             #creamos una lista/tupla donde se reordenan los datos de forma que los vectores se reordenan en lugar de filas 
    #             # en columnas, para que todos los elementos de los vectores coincidan en posicion, es decir, el elemento 0 del
    #             #primer vector coincide en la misma fila que el elemento o del segundo vector, y asi sucesivamente.

    #             #############################################################
    #             #                                                           #
    #             #               INSERT DATA IN DATABASE                     #
    #             #                                                           #
    #             #############################################################


    #             instruction= f"""INSERT INTO  step_current(Date,Hour,Cell_ID,Voltage_mV,Current_mA)
    #             VALUES(?, ?, ?, ?, ?)"""
                

    #             # data_balance_db=list(zip(*data_balance_db))#Importante, lo que hacemos aquí es:
    #             #creamos una lista/tupla donde se reordenan los datos de forma que los vectores se reordenan en lugar de filas 
    #             # en columnas, para que todos los elementos de los vectores coincidan en posicion, es decir, el elemento 0 del
    #             #primer vector coincide en la misma fila que el elemento o del segundo vector, y asi sucesivamente.

    #             self.cursor.executemany(instruction,data_step) #
    #             # Usa execute() si es una sola fila (con una tupla).
    #             # Usa executemany() si tienes múltiples filas (una lista de tuplas).
    #             #executemany, allow us to  execute several instruction in the same time \\ self.cursor.executemany(instruction,data_balance_db
    #             self.conn.commit() #mehtod commit, its makes the changes

    #             print('com14 data saving')
    #             break






    #         else:
    #             pass


    # def draw_soh(self):
    #     # print('draw Function')
    #     # print('Battery SOH R and Battery SOH C')
    #     # 'time: ', self.soh_time_acu,
    #     # 'soh_r_acu: ', self.soh_r_acu,
    #     # 'soh_c_acu: ', self.soh_c_acu
    #     plt.plot(self.soh_time_acu,self.soh_r_acu,color='red',label='SOH R',marker='o')
    #     plt.plot(self.soh_time_acu,self.soh_c_acu,color='blue',label='SOH C',marker='o')
    #     plt.xlabel('Time')
    #     plt.ylabel('Data')
    #     plt.ylim([50.0,100.0])
    #     plt.xticks(rotation=90)
    #     plt.title('Time VS  SOH R and SOH C')
    #     plt.grid(True)
    #     plt.legend()
    #     plt.tight_layout()
    #     # plt.show()
    #     plt.savefig("Draw_soh.png")
    #     plt.close()


    #     report_draw= pd.DataFrame({
    #     'Time': self.soh_time_acu,
    #     'SOH_R': self.soh_r_acu,
    #     'SOH_C' :self.soh_c_acu
    #     })
        
    #     report_draw.to_csv('Data_SOH_R_and_C.csv')       
    #     print('DRAW END')


    # def draw_c2c_bar(self):

    #     # Bar graphic creation
    #     cell_id = np.arange(1,25)

    #     plt.bar(cell_id,self.bar_c2c_cellid_inj,color='blue',label='Injected',alpha=0.5)
    #     plt.bar(cell_id,self.bar_c2c_cellid_sink,color='Red',label='Sinked',alpha=0.5)

    #     plt.title('Cell injected and Cell sinked in C2C operations')
    #     plt.xlabel('Cell ID')
    #     plt.ylabel('Number')
    #     plt.xticks(cell_id)  # Mostrar todas las etiquetas (1 a 24)

    #     plt.grid(axis='y', linestyle='--', alpha=0.5)
    #     plt.legend()
    #     plt.tight_layout()
    #     # plt.show()
    #     plt.savefig("Draw_c2c_bar.png")
    #     plt.close()
   
    #     print('DRAW c2c END')


    # def draw_p2c_bar(self):

    #     # Bar graphic creation
    #     cell_id = np.arange(1,25)

    #     plt.bar(cell_id,self.bar_p2c_cellid_inj,color='blue',label='Injected',alpha=0.5)
        
    #     plt.title('Cell injected in P2C operations')
    #     plt.xlabel('Cell ID')
    #     plt.ylabel('Number')
    #     plt.xticks(cell_id)  # Mostrar todas las etiquetas (1 a 24)

    #     plt.grid(axis='y', linestyle='--', alpha=0.5)
    #     plt.legend()
    #     plt.tight_layout()
    #     # plt.show()
    #     plt.savefig("Draw_p2c_bar.png")

    #     plt.close()       
    #     print('DRAW c2c END')

    
    # def draw_c2c_p2c_cake(self):
    #     # Bar graphic creation
    #     total_operations=[0,0] #[c2c,p2c] 
    #     for i in range(24):
    #         total_operations[0]= total_operations[0] + int(self.bar_c2c_cellid_inj[i]) + int(self.bar_c2c_cellid_sink[i])  #Total operations for c2c
    #         total_operations[1]= total_operations[1] + int(self.bar_p2c_cellid_inj[i])   #Total operations for p2c
        
    #     # print('total_operations: ',total_operations)
    #     plt.pie(total_operations,labels=['C2C: ' + str(int( total_operations[0])),'P2C: ' + str(int( total_operations[1])) ],autopct='%1.1f%%', startangle=90)

        
    #     # Hace que el gráfico tenga forma de círculo exacta
    #     plt.axis('equal')
    #     plt.title('Total Balancing Operations: ' + str( int(total_operations[0] +  total_operations[1])))
    #     plt.legend()
    #     plt.tight_layout()
    #     plt.savefig("Draw_c2c_p2c_cake.png")

    #     plt.close()       
    #     print('DRAW c2c END')        


class DB():

    def __init__(self):
        print("DB Class")
    
    def createDB(self):#Created a database
        conn = sql.connect("bms_life_extension_2025.db") #this command can be use for creating a database or for connecting a database that has been creating before.
        conn.commit()
        conn.close()

    def createTable(self):
        conn = sql.connect("bms_life_extension_2025.db")
        cursor= conn.cursor() #this variable type cursor  allow us to move in Database.

        ##Hay que hacer las tablas para que se hagan de una vez todas de forma conjunta


        cursor.execute( 
            """CREATE TABLE reports(   
            Name TEXT
            )"""
        #This method  is used for creating a table. # CREATE TABLE <table_name>() -> This intruction is used for creating a table inside DB. INSIDE TABLE: 
        )


        cursor.execute(  #this table is for knowing the com14 reports are  in the DB
            """CREATE TABLE reports_stepcurrent(   
            Name TEXT
            )"""
        #This method  is used for creating a table. # CREATE TABLE <table_name>() -> This intruction is used for creating a table inside DB. INSIDE TABLE: 
        )


        
        #balance_info=['0.- Time', '1.- Hour','2.- cell_id_inj','3.- V injected cell','4.-Cell_id_sink','5.-V Sinked cell']        
        cursor.execute( 
            """CREATE TABLE balance(   
            Date            TEXT,
            Hour            TEXT,
            Cell_id_inj     REAL, 
            V_injected_mV   REAL,             
            Cell_id_sink    REAL,
            V_Sinked_mV     REAL,
            V_sink_sub_V_inj_mV    REAL,
            Hour_balancing  REAL,
            Balacing_status TEXT,
            I_PACK_mA        REAL     
            )"""
        )   
        #This method  is used for creating a table. # CREATE TABLE <table_name>() -> This intruction is used for creating a table inside DB. INSIDE TABLE: 
        # cell_p_info=['0.- Time', '1.- Hour','2.- Cell_Id', '3.- Raw cell R0 (mOhm)', '4.- Filtered cell R0 (mOhm)', '5.- Raw cell R (mOhm)', ' 6.- Filtered cell R  (mOhm)', ' 7.- Raw cell C (mF)',
                    #   ' 8.- Filtered cell C (mF)', '  9.- Raw cell SOH R (%)', ' 10.- R_BOL (mOhm)', ' 11.- Filtered cell SOH R (%)', '  12-. New Battery SOH R (%)','  13.- New Battery SOH C (%)']
        
        cursor.execute( 
            """CREATE TABLE balance_p2c(   
            Date            TEXT,
            Hour            TEXT,
            Cell_id_inj     REAL, 
            V_injected_mV   REAL,
            Hour_balancing  REAL,
            Balacing_status TEXT,
            I_PACK_mA       REAL             
            )"""
        )   

       
        cursor.execute( 
            """CREATE TABLE cell_parame(   
            Date            TEXT,
            Hour            TEXT,
            Cell_ID         REAL,
            Raw_Cell_R0_mOhm     REAL,            
            Filtered_Cell_R0_mOhm   REAL,
            Raw_Cell_R_mOhm      REAL,
            Filtered_Cell_R_mOhm    REAL,
            Raw_Cell_C_mF      REAL,
            Filtered_Cell_C_mF   REAL,   
            Raw_Cell_SOH_R_percent  REAL,   
            RBOL             REAL,
            Filtered_Cell_SOH_R_percent  REAL,
            New_Battery_SOH_R_percent  REAL,
            New_Battery_SOH_C_percent  REAL 
            )"""
        )
        #This method  is used for creating a table. # CREATE TABLE <table_name>() -> This intruction is used for creating a table inside DB. INSIDE TABLE: 
        # recal_info=['0.- Time', '1.- Hour','2.- cell_id','3.- V_Cell(mV)','4.-Vt_Estim(mV)','5.-Recalibrated_SOC(%)','6.-Initial_SOC(%)']

        cursor.execute( 
            """CREATE TABLE recalibration(   
            Date            TEXT,
            Hour            TEXT,
            Cell_ID         REAL,
            V_Cell_mV      REAL,             
            Vt_Estim_mV     REAL,
            Recalibrated_SOC_percent        REAL,
            Initial_SOC_percent   REAL
            )"""
        )
        #This method  is used for creating a table. # CREATE TABLE <table_name>() -> This intruction is used for creating a table inside DB. INSIDE TABLE: 
        # soh_info=['0.- Time', '1.- Hour','2.- cell_id','3.-Q BOL (C)','4.-Calculated (Raw) Q (C)','5.-Filtered Q (C)','6.-Initial_SOC(%)','7.-Final SOC (%)','8.-Counted Coulombs','9.-Calculated (Raw) SOH_C (%)','10.-Filtered SOH_C (%)']

        cursor.execute( 
            """CREATE TABLE soh(   
            Date            TEXT,
            Hour            TEXT,
            Cell_ID         REAL,
            Q_BOL_C                   REAL,   
            Calculated_Raw_Q_C        REAL,
            Filtered_Q_C                 REAL,
            Initial_SOC_percent         REAL,
            Final_SOC_percent            REAL,
            Counted_Coulombs            REAL,
            Calculated_Raw_SOH_C_percent   REAL,
            Filtered_SOH_C_percent        REAL,
            Measured_V_mV                 REAL,
            Estimated_Vt_mV               REAL,
            Calculated_VOC_mV             REAL,
            Calculated_Raw_Q_C_V0            REAL,
            Initial_V0_mV                 REAL,
            Final_Estimated_V0_mV         REAL
            )"""
        )
        #This method  is used for creating a table. # CREATE TABLE <table_name>() -> This intruction is used for creating a table inside DB. INSIDE TABLE:         
        
        cursor.execute( 
            """CREATE TABLE q_initial_final(   
            Date            TEXT,
            Hour            TEXT,
            Q               TEXT,
            Status         TEXT
            )"""
        )
        #This method  is used for creating a table. # CREATE TABLE <table_name>() -> This intruction is used for creating a table inside DB. INSIDE TABLE:         
        




        cursor.execute( 
            """CREATE TABLE step_current(   
            Date            TEXT,
            Hour            TEXT,
            Cell_ID         REAL,
            Voltage_mV      REAL,
            Current_mA      REAL
            )"""
        )
        #This method  is used for creating a table. # CREATE TABLE <table_name>() -> This intruction is used for creating a table inside DB. INSIDE TABLE:         
        


        cursor.execute( 
            """CREATE TABLE q_sram(   
            Date            TEXT,
            Hour            TEXT,
            Cell_ID         REAL,
            Q               REAL
            )"""
        )
        #This method  is used for creating a table. # CREATE TABLE <table_name>() -> This intruction is used for creating a table inside DB. INSIDE TABLE:         
        
class export_csv():
    def __init__(self):
        ###__CONECTION WITH DATA BASE__###
        #self.conn = sql.connect(r"C:\Users\josmv1\OneDrive - Cox\Documentos\Programación Python\DataBase_sqlite\NEW_DATABASE_2025\Codes\\bms_life_extension_2025.db")
        self.conn = sql.connect(ROOT_2 / "Codes" / "bms_life_extension_2025.db")

        self.cursor= self.conn.cursor() #this variable type cursor  allow us to move in Database.
        print('DB activated')

    def table_to_csv(self,table):
        print('Table to .CSV')
        # Leer tabla en DataFrame
        df = pd.read_sql_query("SELECT * FROM " + table, self.conn)
        # df=df.replace('.',',',regex=False) #regex is for character chain.


        # Exportar a CSV
        df.to_csv(ROOT_2 / "CSV_tables"/str(table + '.csv'),sep=';',decimal=',', index=False)

        self.conn.close()









# if __name__=='__main__':
# # #     #For the  database creation
#     database=DB()
#     database.createDB()
#     database.createTable()

#     # # For including data inside in the database
    # data_Acquired=Acquire()
    # data_Acquired.search_report()

#     #For testing export_csv
#     # exp=export_csv()
#     # exp.table_to_csv('balance')


    