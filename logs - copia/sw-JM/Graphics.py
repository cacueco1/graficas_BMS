# -*- coding: utf-8 -*-
"""
Created on Thu August 12 11:53:25 2025

@author: JoseMV (josmv1)
"""

import pandas as pd
import time
from datetime import datetime
import numpy as np
import sqlite3 as sql


import glob 
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.dates as mdates
import os



## For path absolute
from pathlib import Path
import sys

# BASE = Path(__file__).resolve()
# ROOT_1 = BASE.parents[0] 
# ROOT_2 = BASE.parents[1] 

def get_base_path():
    if hasattr(sys, "_MEIPASS"):
        return Path(sys._MEIPASS)
    return Path(__file__).resolve().parent

BASE = get_base_path()
ROOT_2 = BASE.parents[0] 

# print('ROOT_1',ROOT_1) #File path where you can find this code -- example: ROOT_1 C:\Users\josmv1\OneDrive - Cox\Documentos\Programación Python\DataBase_sqlite\NEW_DATABASE_2025\Codes
# print('ROOT_2',ROOT_2) #File path  origin. -- example: ROOT_2 C:\Users\josmv1\OneDrive - Cox\Documentos\Programación Python\DataBase_sqlite\NEW_DATABASE_2025
# time.sleep(10)


class graphic_bms():

    def __init__(self):
        pass


    def rutine(self):
        self.open_db()
        self.file_creator()
        self.soh_r()
        self.eoc_eod()
        self.draw_soh()
        self.draw_c2c_bar()
        self.draw_p2c_bar()
        plt.close('all')
        print('End Graphics')
    
    def open_db(self):
        ###__CONECTION WITH DATA BASE__###
        self.conn = sql.connect(ROOT_2 / "Codes" / "bms_life_extension_2025.db")
        self.cursor= self.conn.cursor() #this variable type cursor  allow us to move in Database.
        print('DB activated')

    def file_creator(self):
        #Current time
        timestr=time.strftime("%Y%m%d-%H%M%S")
        #Current path
        # current_dir=os.path.dirname(os.path.abspath(__file__))
        current_dir=(ROOT_2)
        #Directory Created
        # file_name='Graphics_' + str(timestr)
        file_name='Graphics'
        # os.mkdir(file_name)
        self.directory= ROOT_2 / file_name
       

        ###__CONECTION WITH DATA BASE__###
        self.conn = sql.connect(ROOT_2 / "Codes" / "bms_life_extension_2025.db")
        self.cursor= self.conn.cursor() #this variable type cursor  allow us to move in Database.
        print('DB activated')
    


    def v_cell_time(self):
        print('v_cell_time')
        plt.clf()
        plt.close()        
        #Variables
        date=[]
        hour=[]
        cell_id=[]
        vcell=[]
        vec = [[] for _ in range(25)] #Create a vector of vectros with 25 position.
        vg=[]
        tg=[]
        
        #Data getting of recalibration table.
        instruction= f"SELECT Date, Hour,Cell_ID, V_Cell_mV  FROM recalibration" # It can use LIKE for searching a similar parameter in the database
        #intruction is a string with sql format |||  #DESC ordered the list in the
        self.cursor.execute(instruction)
        # vcell=self.cursor.fetchall() #fetchall returned all the data selected in the instruction
                                    #fetchone returned only one data,
        
        for date_b, hour_b,cell_id_b, vcell_b in self.cursor.fetchall():
            date.append(date_b)
            hour.append(hour_b)
            cell_id.append(cell_id_b)
            vcell.append(vcell_b)

        
        for c in range(1,25,1):
            # print('Cell_id: ', c)
            tg=[]
            vg=[]
            for i in range(len(vcell)):
                if float(cell_id[i])==float(c):
                    vg.append(vcell[i])
                    tg.append(datetime.strptime((date[i]+' '+ hour[i]), "%Y-%m-%d %H:%M:%S"))
                else:
                    pass
            # print('End Data: ', c )

            plt.plot(tg,vg,color='red',label='SOH_R',marker='o')
            plt.xlabel('Time')
            plt.ylabel('Vcell')
            plt.title('Vcell vs Time')
            plt.savefig(self.directory / "v_cell_time.png")
            plt.close()
        # plt.show()



    def soh_r(self):
        print('soh_r')
        plt.clf()
        plt.close()        
        date=[]
        hour=[]
        date_hour=[]
        cell_id=[]
        soh_r_per=[]
        r=[]
        r_0=[]
        sum=[]
        sum_g=[]
        t_g=[]
        
        #Data getting of recalibration table.
        instruction= f"SELECT Date, Hour,Cell_ID, New_Battery_SOH_R_percent, Filtered_Cell_R_mOhm, Filtered_Cell_R0_mOhm FROM cell_parame" # It can use LIKE for searching a similar parameter in the database
        #intruction is a string with sql format |||  #DESC ordered the list in the
        self.cursor.execute(instruction)
        # vcell=self.cursor.fetchall() #fetchall returned all the data selected in the instruction
                                    #fetchone returned only one data,
        


        for date_b, hour_b,cell_id_b, sohr_b,r_b,r_0_b in self.cursor.fetchall():
            date.append(date_b)
            hour.append(hour_b)
            date_hour.append((date_b +' ' + hour_b))
            cell_id.append(cell_id_b)
            soh_r_per.append(sohr_b)
            r.append(r_b)
            r_0.append(r_0_b)
        
        # print('First Data: ' ,len(date), len(soh_r_per))
        


        
        #Graphic  SOH R vs Cicles
        plt.figure(figsize=(18, 14))
        plt.scatter(date_hour,soh_r_per,color='blue',marker='o') #Only points
        plt.xlabel('Cycles')
        plt.ylabel('SOH R Battery')
        plt.title('SOH R vs Cycles')
        plt.xticks([]) #Dont show the X axis legend
        # plt.legend(loc='center left', bbox_to_anchor=(1, 0.5))
        plt.tight_layout()
        plt.savefig(self.directory / "SOH_R_vs_Cycles.png")
        plt.close()
        # plt.show()


        #Graphic  SOH R vs Time
        date_hour=[] #variable reboot
        for i in range(len(date)):
            date_hour.append(datetime.strptime((date[i]+' '+ hour[i]), "%Y-%m-%d %H:%M:%S"))
            



        plt.figure(figsize=(18, 14))
        plt.scatter(date_hour,soh_r_per,color='blue',marker='o') #Only points
        plt.xlabel('Time')
        plt.ylabel('SOH R Battery')
        plt.title('SOH R vs Time')
        # plt.legend(loc='center left', bbox_to_anchor=(1, 0.5))

        plt.tight_layout()
        plt.savefig(self.directory / "SOH_R_vs_Time.png")
        plt.close()
        # plt.show()


        #Graphic R+R0 vs Time

        date_hour=[] #variable reboot
        for i in range(len(date)):
            date_hour.append(datetime.strptime((date[i]+' '+ hour[i]), "%Y-%m-%d %H:%M:%S"))
            sum.append(float(r[i])+float(r_0[i]))

        v_id=[1,9,17,25]
        for n in range(len(v_id)-1):    
            initial= v_id[n]
            final= v_id[n+1]

            # Graphic Creation  This is for the  creation of two graphics at the same time.
            # r_ro_date & r_ro_point GRAPHIC
            figure_r_date=plt.figure(figsize=(18, 14))
            ax_r_date=figure_r_date.add_subplot(111) # the argumen 111 - means  1  row, 1 column , 1 graphic
            #SOC GRAPHIC
            figure_r_point=plt.figure(figsize=(18, 14))
            ax_r_point=figure_r_point.add_subplot(111) # the argumen 111 - means  1  row, 1 column , 1 graphic

            for c in range(initial,final,1):
                t_g=[]
                sum_g=[]
                t_g_point=[]
                point=0
                for i in range(len(sum)):

                    # print('cell_id[i]: ', cell_id[i], 'float(c): ', float(c))
                    if float(cell_id[i])==float(c):
                        sum_g.append(sum[i])
                        t_g.append(date_hour[i])
                        t_g_point.append(point)
                        point=point + 1 #This is for the creation of a point range for the graphics
                        # print('t_g: ',t_g)
                        # print('sum_g: ',sum_g)
                    else:
                        pass

                ax_r_date.scatter(t_g,sum_g,label='Cell ID ' + str(c),marker='o') #Only points
                ax_r_point.scatter(t_g_point,sum_g,label='Cell ID ' + str(c),marker='o') #Only points
                

            #For the ax_r_date
            # plt.ylim(0,200)
            # plt.xlabel('Time')
            # plt.ylabel('R + R0 (mohm)')
            # plt.ylim(90,125)
            # plt.title('R + R0 vs Time')        
            # plt.show()
            
            #trend line 
      
            # print('t_g: ',t_g)
            # print('sum_g: ',sum_g)




            x_num=mdates.date2num(t_g)


            m, b = np.polyfit(x_num, sum_g, 1)  # recta: grado 1
            ax_r_date.plot(t_g, m*x_num + b, color="red", label="Trend Line",linewidth=3)


            ax_r_date.set_xlabel('Time')
            ax_r_date.set_ylabel('R + R0 (mohm)')
            ax_r_date.set_title('R + R0 vs Time')
            ax_r_date.set_ylim(90,125)
            ax_r_date.legend(fontsize=16,loc='center left', bbox_to_anchor=(1, 0.5))
            figure_r_date.tight_layout()
            figure_r_date.savefig(self.directory  / str("R+R0_vs_Time_" + str(final)+ ".png"))

            #For the ax_r_point

            #trend line 
            x_num=mdates.date2num(t_g_point)
            m, b = np.polyfit(x_num, sum_g, 1)  # recta: grado 1
            ax_r_point.plot(t_g_point, m*x_num + b, color="red", label="Trend Line",linewidth=3)
            
            ax_r_point.set_xlabel('Cycle')
            ax_r_point.set_ylabel('R + R0 (mohm)')
            ax_r_point.set_title('R + R0 vs Cycles')
            ax_r_point.set_ylim(90,125)
            ax_r_point.set_xticks([]) #Dont show the X axis legend
            ax_r_point.legend(fontsize=16,loc='center left', bbox_to_anchor=(1, 0.5))
            figure_r_point.tight_layout()
            figure_r_point.savefig(self.directory /  str("R+R0_vs_Cycles_" + str(final)+ ".png"))


            ax_r_date.clear()
            ax_r_point.clear()
            plt.close()
            # plt.show()




    def eoc_eod(self):
        print('eoc_eod')
        plt.clf()
        plt.close()        
        ##EOC##
        #Variables
        date=[]
        hour=[]
        cell_id=[]
        vcell=[]
        initial_soc=[]
        final_soc=[]
        coulombs=[]

        # vec = [[] for _ in range(25)] #Create a vector of vectros with 25 position.
        vg_eoc=[]
        tg_eoc=[]
        vg_eod=[]
        tg_eod=[]    
        soc_eoc=[]
        soc_eod=[]
        #For all data
        all_cell_eoc=[]
        all_cell_eod=[]
        all_t_eod=[]
        all_t_eoc=[]
        all_v_eod=[]
        all_v_eoc=[]
        all_soc_eoc=[]
        all_soc_eod=[]
        all_cycles_eoc=[]
        all_cycles_eod=[]


        #Data getting of recalibration table.
        instruction= f"SELECT Date, Hour,Cell_ID, Initial_SOC_percent, Final_SOC_percent, Counted_Coulombs , Measured_V_mV  FROM soh" # It can use LIKE for searching a similar parameter in the database
        #intruction is a string with sql format |||  #DESC ordered the list in the
        self.cursor.execute(instruction)
        # vcell=self.cursor.fetchall() #fetchall returned all the data selected in the instruction
                                    #fetchone returned only one data,
        
        for date_b, hour_b,cell_id_b, initial_soc_b, final_soc_b, coulombs_b, vcell_b in self.cursor.fetchall():
            date.append(date_b)
            hour.append(hour_b)
            cell_id.append(cell_id_b)
            vcell.append(vcell_b)
            initial_soc.append(initial_soc_b)
            final_soc.append(final_soc_b)
            coulombs.append(coulombs_b)



        v_id=[1,9,17,25]
        for n in range(len(v_id)-1):    
            initial= v_id[n]
            final= v_id[n+1]

            # Graphic Creation  This is for the  creation of two graphics at the same time.
            #EOC & EOD GRAPHIC 
            figure_eo=plt.figure(figsize=(18, 14)) #SIZE CONFIGURATION
            ax_eo=figure_eo.add_subplot(111) # the argumen 111 - means  1  row, 1 column , 1 graphic
            #SOC GRAPHIC
            figure_soc=plt.figure(figsize=(18, 14))
            ax_soc=figure_soc.add_subplot(111) # the argumen 111 - means  1  row, 1 column , 1 graphic

            # Graphic Creation  This is for the  creation of two graphics at the same time.
            #EOC & EOD  and SOC GRAPHIC , but with cycles as reference. (not time)     
            figure_eo_cycle=plt.figure(figsize=(18, 14))
            ax_eo_cycle=figure_eo_cycle.add_subplot(111) # the argumen 111 - means  1  row, 1 column , 1 graphic
            #SOC GRAPHIC
            figure_soc_cycle=plt.figure(figsize=(18, 14))
            ax_soc_cycle=figure_soc_cycle.add_subplot(111) # the argumen 111 - means  1  row, 1 column , 1 graphic
            


            for c in range(initial,final,1): # Each Cell_ID

                #Variables reboot
                tg_eoc=[]
                vg_eoc=[]
                soc_eoc=[]
                tg_eod=[]
                vg_eod=[]
                soc_eod=[]
                v_cycle_eoc=[]
                v_cycle_eod=[]
                cycle=0


                #data_eoc_eod=[]  this variables are for filtering of data
                cell_id_eoc_eod=[]
                date_eoc_eoc=[]
                hour_eoc_eod=[]
                vcell_eoc_eod=[]
                coulombs_eoc_eod=[]
                final_soc_eoc_eod=[]

                for i in range(len(date)):
                    if ' ' in str(final_soc[i]): #Error in Data
                        pass
                    else:
                        if len(str(cell_id[i]))<5: #filtering data
                            if float(cell_id[i])==float(c):# Each Cell_ID
                                # data_eoc_eod.append([,,,,])
                                cell_id_eoc_eod.append(cell_id[i])
                                date_eoc_eoc.append(date[i])
                                hour_eoc_eod.append(hour[i])
                                vcell_eoc_eod.append(vcell[i])
                                final_soc_eoc_eod.append(final_soc[i])
                                if len(str(coulombs[i])) < 9: #Filtered data
                                    coulombs_eoc_eod.append(coulombs[i])
                                else:
                                    coulombs_eoc_eod.append(coulombs[i-1])
                                    pass

                                # print(data_eoc_eod)

                                # if i+1 != len(date): #Firts value, we can not compare with anything.
                                #     print(i)
                                #     print('cell_id[i]): ',cell_id[i])
                                #     print('DaTE: ', date[i]+' '+ hour[i] ,'coulombs[i]: ', coulombs[i])
                                #     print(i+1)
                                #     print('cell_id[i]): ',cell_id[i+1])
                                #     print('Date: ',date[i+1]+' '+ hour[i+1] , 'coulombs[i+1]: ',coulombs[i+1])
                                #     time.sleep(2)

                                    # if coulombs[i] >0 and coulombs[i+1]<0: #EOC detecting
                                    #     print('EOC with Vcell: ',vcell[i] )
                                    #     time.sleep(0.5)
                                    #     tg_eoc.append(datetime.strptime((date[i]+' '+ hour[i]), "%Y-%m-%d %H:%M:%S"))
                                    #     vg_eoc.append(vcell[i])
                                    #     soc_eoc.append(final_soc[i])
                                    #     all_cell_eoc.append(c)
                                    #     v_cycle_eoc.append(i)

                                    

                                    # elif coulombs[i]<0 and coulombs[i+1]>0: #EOD detecting
                                    #     print('EOD with Vcell: ',vcell[i] )
                                    #     time.sleep(0.5)
                                    #     tg_eod.append(datetime.strptime((date[i]+' '+ hour[i]), "%Y-%m-%d %H:%M:%S"))
                                    #     vg_eod.append(vcell[i])
                                    #     soc_eod.append(final_soc[i])
                                    #     all_cell_eod.append(c)
                                    #     v_cycle_eod.append(i)
                                    


                                    # else:
                                    #     pass
                                                         


                                # else:
                                #     pass

               
                            else:
                                pass 
                        else:
                            pass
                
                # print(len(cell_id_eoc_eod))
                # print(len(coulombs_eoc_eod))


                for j in range(len(cell_id_eoc_eod)):
                    # print(len(coulombs_eoc_eod), j, j+1)

                    if j+1 < len(cell_id_eoc_eod): #Firts value, we can not compare with anything.

                        # print(coulombs_eoc_eod[j] ,'    ', coulombs_eoc_eod[j+1])
                        if coulombs_eoc_eod[j] >0 and coulombs_eoc_eod[j+1]<0: #EOC detecting

                            # print('EOC (+ AND -) ->  coulombs_eoc_eod[j]: ', coulombs_eoc_eod[j], ' coulombs_eoc_eod[j+1]: ', coulombs_eoc_eod[j+1])
                            # # print('EOC with Vcell: ',vcell_eoc_eod[j] )
                            # time.sleep(1)
                            tg_eoc.append(datetime.strptime((date_eoc_eoc[j]+' '+ hour_eoc_eod[j]), "%Y-%m-%d %H:%M:%S"))
                            vg_eoc.append(vcell_eoc_eod[j])
                            soc_eoc.append(final_soc_eoc_eod[j])
                            all_cell_eoc.append(float(cell_id_eoc_eod[j]))
                            v_cycle_eoc.append(j)

                        

                        elif coulombs_eoc_eod[j]<0 and coulombs_eoc_eod[j+1]>0: #EOD detecting
                            # # print('EOD (- AND +) -> coulombs_eoc_eod[j]: ', coulombs_eoc_eod[j], ' coulombs_eoc_eod[j+1]: ', coulombs_eoc_eod[j+1])
                            # # print('EOD with Vcell: ',vcell[i] )
                            # time.sleep(1)
                            tg_eod.append(datetime.strptime((date_eoc_eoc[j]+' '+ hour_eoc_eod[j]), "%Y-%m-%d %H:%M:%S"))
                            vg_eod.append(vcell_eoc_eod[j])
                            soc_eod.append(final_soc_eoc_eod[j])
                            all_cell_eod.append(float(cell_id_eoc_eod[j]))
                            v_cycle_eod.append(j)
                        


                        else:
                            pass
                    else:
                        pass




                #For saving all time               
                all_t_eoc=all_t_eoc+tg_eoc
                all_t_eod=all_t_eod+tg_eod

                #For saving all voltage
                all_v_eoc=all_v_eoc+vg_eoc
                all_v_eod=all_v_eod+vg_eod
                
                #For saving all SOC
                all_soc_eoc=all_soc_eoc+soc_eoc
                all_soc_eod=all_soc_eod+soc_eod

                #For saving all cycles
                all_cycles_eoc=all_cycles_eoc+ v_cycle_eoc
                all_cycles_eod=all_cycles_eod+ v_cycle_eod

                

                #EOC & EOD GRAPHIC
                # print('tg_eoc:' ,len(tg_eoc))
                # print('vg_eoc:' ,len(vg_eoc))
                # print('tg_eod:' ,len(tg_eod))
                # print('vg_eod:' ,len(vg_eod))

                ax_eo.scatter(tg_eoc,vg_eoc,label='EOC Cell_ID ' + str(c) ,marker='o')
                ax_eo.scatter(tg_eod,vg_eod,label='EOD Cell_ID ' + str(c) ,marker='o')
                ax_eo_cycle.scatter(v_cycle_eoc,vg_eoc,label='EOC Cell_ID ' + str(c) ,marker='o')
                ax_eo_cycle.scatter(v_cycle_eod,vg_eod,label='EOD Cell_ID ' + str(c) ,marker='o')

                #SOC GRAPHIC
                # print('EOC: ', len(tg_eoc),len(soc_eoc))
                # print('EOD: ', len(tg_eod),len(soc_eod))
                ax_soc.scatter(tg_eoc,soc_eoc, label='EOC Cell_ID ' + str(c) ,marker='o')
                ax_soc.scatter(tg_eod,soc_eod,label='EOD Cell_ID ' + str(c) ,marker='o')
                ax_soc_cycle.scatter(v_cycle_eoc,soc_eoc, label='EOC Cell_ID ' + str(c) ,marker='o')
                ax_soc_cycle.scatter(v_cycle_eod,soc_eod,label='EOD Cell_ID ' + str(c) ,marker='o')


            #EOC & EOD GRAPHIC   
            #trend line
            #EXAMPLE:
            # Ajuste lineal (recta de tendencia)
            # m, b = np.polyfit(x, y, 1)  # recta: grado 1
            # plt.plot(x, m*x + b, color="red", label="Línea de tendencia")

            #trend line EOC
            x_num=mdates.date2num(all_t_eoc)
            m, b = np.polyfit(x_num, all_v_eoc, 1)  # recta: grado 1
            ax_eo.plot(all_t_eoc, m*x_num + b, color="red", label="EOC Trend Line")
            #trend line EOC with CYCLES IN X AXIS
            m, b = np.polyfit(all_cycles_eoc,all_v_eoc, 1)
            ax_eo_cycle.plot(all_cycles_eoc, m*np.array(all_cycles_eoc)+ b, color="red", label="EOC Trend Line")


            #trend line EOD
            x_num=mdates.date2num(all_t_eod)
            m, b = np.polyfit(x_num, all_v_eod, 1)  # recta: grado 1
            ax_eo.plot(all_t_eod, m*x_num + b, color="red", label="EOD Trend Line")
            #trend line EOD with CYCLES IN X AXIS
            m, b = np.polyfit(all_cycles_eod,all_v_eod, 1)
            ax_eo_cycle.plot(all_cycles_eod, m*np.array(all_cycles_eod)+ b, color="red", label="EOD Trend Line")

            #Grapich EOC and EOD with time
            ax_eo.set_xlabel('Time')
            ax_eo.set_ylabel('Vcell')
            ax_eo.set_title('EOC and EOD')
            ax_eo.legend(fontsize=16,loc='center left', bbox_to_anchor=(1, 0.5))
            
            figure_eo.tight_layout()
            figure_eo.savefig(self.directory / str("EOC&EOD_vs_Time_" + str(final)+ ".png"))
            #Grapich EOC and EOD with cycles
            ax_eo_cycle.set_xlabel('Cycle')
            ax_eo_cycle.set_xticks([]) #Dont show the X axis legend
            ax_eo_cycle.set_ylabel('Vcell')
            ax_eo_cycle.set_title('EOC and EOD')
            ax_eo_cycle.legend(fontsize=16,loc='center left', bbox_to_anchor=(1, 0.5))
            figure_eo_cycle.tight_layout()
            figure_eo_cycle.savefig(self.directory / str("EOC&EOD_vs_Cycle_" + str(final)+ ".png"))



            ##################SOC GRAPHIC#####################################
            #trend line SOC EOC with time
            x_num=mdates.date2num(all_t_eoc)
            m, b = np.polyfit(x_num, all_soc_eoc, 1)  # recta: grado 1
            ax_soc.plot(all_t_eoc, m*x_num + b, color="red", label=" SOC EOC Trend Line")
             #trend line SOC EOC with Cycles
            m, b = np.polyfit(all_cycles_eoc,all_soc_eoc, 1)
            ax_soc_cycle.plot(all_cycles_eoc, m*np.array(all_cycles_eoc)+ b, color="red", label=" SOC EOC Trend Line")

            #trend line SOC EOD with time
            x_num=mdates.date2num(all_t_eod)
            m, b = np.polyfit(x_num, all_soc_eod, 1)  # recta: grado 1
            ax_soc.plot(all_t_eod, m*x_num + b, color="red", label="SOC EOD Trend Line")
             #trend line SOC EOD with cycles
            m, b = np.polyfit(all_cycles_eod,all_soc_eod, 1)
            ax_soc_cycle.plot(all_cycles_eod, m*np.array(all_cycles_eod)+ b, color="red", label="SOC EOD Trend Line")


            #Grapich soc with time
            ax_soc.set_xlabel('Time')
            ax_soc.set_ylabel('SOC')
            ax_soc.set_title('SOC Data vs TIME')
            ax_soc.legend(fontsize=16,loc='center left', bbox_to_anchor=(1, 0.5))
            figure_soc.tight_layout()
            figure_soc.savefig(self.directory / str("SOC_vs_Time_" + str(final)+ ".png"))

            #Grapich soc with Cycles
            ax_soc_cycle.set_xlabel('Cycle')
            ax_soc_cycle.set_xticks([]) #Dont show the X axis legend
            ax_soc_cycle.set_ylabel('SOC')
            ax_soc_cycle.set_title('SOC Data vs Cycle')
            ax_soc_cycle.legend(fontsize=16,loc='center left', bbox_to_anchor=(1, 0.5))
            figure_soc_cycle.tight_layout()
            figure_soc_cycle.savefig(self.directory / str("SOC_vs_Cycle_" + str(final)+ ".png"))


            ax_eo.clear()
            ax_eo_cycle.clear()
            ax_soc.clear()
            ax_soc_cycle.clear()
            plt.close()
            #plt.show()

         

    # def eoc_eod(self):
    #     print('eoc_eod')
    #     plt.clf()
    #     plt.close()        
    #     ##EOC##
    #     #Variables
    #     date=[]
    #     hour=[]
    #     cell_id=[]
    #     vcell=[]
    #     initial_soc=[]
    #     final_soc=[]
    #     coulombs=[]

    #     # vec = [[] for _ in range(25)] #Create a vector of vectros with 25 position.
    #     vg_eoc=[]
    #     tg_eoc=[]
    #     vg_eod=[]
    #     tg_eod=[]    
    #     soc_eoc=[]
    #     soc_eod=[]
    #     #For all data
    #     all_cell_eoc=[]
    #     all_cell_eod=[]
    #     all_t_eod=[]
    #     all_t_eoc=[]
    #     all_v_eod=[]
    #     all_v_eoc=[]
    #     all_soc_eoc=[]
    #     all_soc_eod=[]
    #     all_cycles_eoc=[]
    #     all_cycles_eod=[]


    #     #Data getting of recalibration table.
    #     instruction= f"SELECT Date, Hour,Cell_ID, Initial_SOC_percent, Final_SOC_percent, Counted_Coulombs , Measured_V_mV  FROM soh" # It can use LIKE for searching a similar parameter in the database
    #     #intruction is a string with sql format |||  #DESC ordered the list in the
    #     self.cursor.execute(instruction)
    #     # vcell=self.cursor.fetchall() #fetchall returned all the data selected in the instruction
    #                                 #fetchone returned only one data,
        
    #     for date_b, hour_b,cell_id_b, initial_soc_b, final_soc_b, coulombs_b, vcell_b in self.cursor.fetchall():
    #         date.append(date_b)
    #         hour.append(hour_b)
    #         cell_id.append(cell_id_b)
    #         vcell.append(vcell_b)
    #         initial_soc.append(initial_soc_b)
    #         final_soc.append(final_soc_b)
    #         coulombs.append(coulombs_b)


    #     v_id=[1,9,17,25]
    #     for n in range(len(v_id)-1):    
    #         initial= v_id[n]
    #         final= v_id[n+1]

    #         # Graphic Creation  This is for the  creation of two graphics at the same time.
    #         #EOC & EOD GRAPHIC
    #         figure_eo=plt.figure()
    #         ax_eo=figure_eo.add_subplot(111) # the argumen 111 - means  1  row, 1 column , 1 graphic
    #         #SOC GRAPHIC
    #         figure_soc=plt.figure()
    #         ax_soc=figure_soc.add_subplot(111) # the argumen 111 - means  1  row, 1 column , 1 graphic

    #         # Graphic Creation  This is for the  creation of two graphics at the same time.
    #         #EOC & EOD  and SOC GRAPHIC , but with cycles as reference. (not time)     
    #         figure_eo_cycle=plt.figure()
    #         ax_eo_cycle=figure_eo_cycle.add_subplot(111) # the argumen 111 - means  1  row, 1 column , 1 graphic
    #         #SOC GRAPHIC
    #         figure_soc_cycle=plt.figure()
    #         ax_soc_cycle=figure_soc_cycle.add_subplot(111) # the argumen 111 - means  1  row, 1 column , 1 graphic
            


    #         for c in range(initial,final,1): # Each Cell_ID

    #             #Variables reboot
    #             tg_eoc=[]
    #             vg_eoc=[]
    #             soc_eoc=[]
    #             tg_eod=[]
    #             vg_eod=[]
    #             soc_eod=[]
    #             v_cycle_eoc=[]
    #             v_cycle_eod=[]
    #             cycle=0

    #             for i in range(len(date)):
    #                 if ' ' in str(final_soc[i]): #Error in Data
    #                     pass
    #                 else:
    #                     if len(str(cell_id[i]))<5:
    #                         if float(cell_id[i])==float(c):# Each Cell_ID

    #                             #if float(86.5) <= float(final_soc[i]) <= float(87.0):
    #                                 if float(vcell[i]) >= 4000: #3.85V
    #                                     tg_eoc.append(datetime.strptime((date[i]+' '+ hour[i]), "%Y-%m-%d %H:%M:%S"))
    #                                     vg_eoc.append(vcell[i])
    #                                     soc_eoc.append(final_soc[i])
    #                                     all_cell_eoc.append(c)
    #                                     v_cycle_eoc.append(i)
    #                                 # all_soc_eoc.append(final_soc[i])
            
    #                                 else:
    #                                     pass


    #                             #elif float(65.0) <= float(final_soc[i]) <= float(67.0):
    #                                 if float(vcell[i]) < 4000: #3.85V
    #                                     tg_eod.append(datetime.strptime((date[i]+' '+ hour[i]), "%Y-%m-%d %H:%M:%S"))
    #                                     vg_eod.append(vcell[i])
    #                                     soc_eod.append(final_soc[i])
    #                                     all_cell_eod.append(c)
    #                                     v_cycle_eod.append(i)
    #                                 #  all_soc_eod.append(final_soc[i])
    #                                 else:
    #                                     pass

    #                             #else:
    #                                 #pass
    #                         else:
    #                             pass 
    #                     else:
    #                         pass
                
    #             #For saving all time               
    #             all_t_eoc=all_t_eoc+tg_eoc
    #             all_t_eod=all_t_eod+tg_eod

    #             #For saving all voltage
    #             all_v_eoc=all_v_eoc+vg_eoc
    #             all_v_eod=all_v_eod+vg_eod
                
    #             #For saving all SOC
    #             all_soc_eoc=all_soc_eoc+soc_eoc
    #             all_soc_eod=all_soc_eod+soc_eod

    #             #For saving all cycles
    #             all_cycles_eoc=all_cycles_eoc+ v_cycle_eoc
    #             all_cycles_eod=all_cycles_eod+ v_cycle_eod




    #             #EOC & EOD GRAPHIC
    #             ax_eo.scatter(tg_eoc,vg_eoc,label='EOC Cell_ID ' + str(c) ,marker='o')
    #             ax_eo.scatter(tg_eod,vg_eod,label='EOD Cell_ID ' + str(c) ,marker='o')
    #             ax_eo_cycle.scatter(v_cycle_eoc,vg_eoc,label='EOC Cell_ID ' + str(c) ,marker='o')
    #             ax_eo_cycle.scatter(v_cycle_eod,vg_eod,label='EOD Cell_ID ' + str(c) ,marker='o')

    #             #SOC GRAPHIC
    #             # print('EOC: ', len(tg_eoc),len(soc_eoc))
    #             # print('EOD: ', len(tg_eod),len(soc_eod))
    #             ax_soc.scatter(tg_eoc,soc_eoc, label='EOC Cell_ID ' + str(c) ,marker='o')
    #             ax_soc.scatter(tg_eod,soc_eod,label='EOD Cell_ID ' + str(c) ,marker='o')
    #             ax_soc_cycle.scatter(v_cycle_eoc,soc_eoc, label='EOC Cell_ID ' + str(c) ,marker='o')
    #             ax_soc_cycle.scatter(v_cycle_eod,soc_eod,label='EOD Cell_ID ' + str(c) ,marker='o')


    #         #EOC & EOD GRAPHIC   
    #         #trend line
    #         #EXAMPLE:
    #         # Ajuste lineal (recta de tendencia)
    #         # m, b = np.polyfit(x, y, 1)  # recta: grado 1
    #         # plt.plot(x, m*x + b, color="red", label="Línea de tendencia")

    #         #trend line EOC
    #         x_num=mdates.date2num(all_t_eoc)
    #         m, b = np.polyfit(x_num, all_v_eoc, 1)  # recta: grado 1
    #         ax_eo.plot(all_t_eoc, m*x_num + b, color="red", label="EOC Trend Line")
    #         #trend line EOC with CYCLES IN X AXIS
    #         m, b = np.polyfit(all_cycles_eoc,all_v_eoc, 1)
    #         ax_eo_cycle.plot(all_cycles_eoc, m*np.array(all_cycles_eoc)+ b, color="red", label="EOC Trend Line")


    #         #trend line EOD
    #         x_num=mdates.date2num(all_t_eod)
    #         m, b = np.polyfit(x_num, all_v_eod, 1)  # recta: grado 1
    #         ax_eo.plot(all_t_eod, m*x_num + b, color="red", label="EOD Trend Line")
    #         #trend line EOD with CYCLES IN X AXIS
    #         m, b = np.polyfit(all_cycles_eod,all_v_eod, 1)
    #         ax_eo_cycle.plot(all_cycles_eod, m*np.array(all_cycles_eod)+ b, color="red", label="EOD Trend Line")

    #         #Grapich EOC and EOD with time
    #         ax_eo.set_xlabel('Time')
    #         ax_eo.set_ylabel('Vcell')
    #         ax_eo.set_title('EOC and EOD')
    #         ax_eo.legend(loc='center left', bbox_to_anchor=(1, 0.5))
    #         figure_eo.tight_layout()
    #         figure_eo.savefig(self.directory / str("EOC&EOD_vs_Time_" + str(final)+ ".png"))
    #         #Grapich EOC and EOD with cycles
    #         ax_eo_cycle.set_xlabel('Cycle')
    #         ax_eo_cycle.set_xticks([]) #Dont show the X axis legend
    #         ax_eo_cycle.set_ylabel('Vcell')
    #         ax_eo_cycle.set_title('EOC and EOD')
    #         ax_eo_cycle.legend(loc='center left', bbox_to_anchor=(1, 0.5))
    #         figure_eo_cycle.tight_layout()
    #         figure_eo_cycle.savefig(self.directory / str("EOC&EOD_vs_Cycle_" + str(final)+ ".png"))



    #         ##################SOC GRAPHIC#####################################
    #         #trend line SOC EOC with time
    #         x_num=mdates.date2num(all_t_eoc)
    #         m, b = np.polyfit(x_num, all_soc_eoc, 1)  # recta: grado 1
    #         ax_soc.plot(all_t_eoc, m*x_num + b, color="red", label=" SOC EOC Trend Line")
    #          #trend line SOC EOC with Cycles
    #         m, b = np.polyfit(all_cycles_eoc,all_soc_eoc, 1)
    #         ax_soc_cycle.plot(all_cycles_eoc, m*np.array(all_cycles_eoc)+ b, color="red", label=" SOC EOC Trend Line")

    #         #trend line SOC EOD with time
    #         x_num=mdates.date2num(all_t_eod)
    #         m, b = np.polyfit(x_num, all_soc_eod, 1)  # recta: grado 1
    #         ax_soc.plot(all_t_eod, m*x_num + b, color="red", label="SOC EOD Trend Line")
    #          #trend line SOC EOD with cycles
    #         m, b = np.polyfit(all_cycles_eod,all_soc_eod, 1)
    #         ax_soc_cycle.plot(all_cycles_eod, m*np.array(all_cycles_eod)+ b, color="red", label="SOC EOD Trend Line")


    #         #Grapich soc with time
    #         ax_soc.set_xlabel('Time')
    #         ax_soc.set_ylabel('SOC')
    #         ax_soc.set_title('SOC Data vs TIME')
    #         ax_soc.legend(loc='center left', bbox_to_anchor=(1, 0.5))
    #         figure_soc.tight_layout()
    #         figure_soc.savefig(self.directory / str("SOC_vs_Time_" + str(final)+ ".png"))

    #         #Grapich soc with Cycles
    #         ax_soc_cycle.set_xlabel('Cycle')
    #         ax_soc_cycle.set_xticks([]) #Dont show the X axis legend
    #         ax_soc_cycle.set_ylabel('SOC')
    #         ax_soc_cycle.set_title('SOC Data vs Cycle')
    #         ax_soc_cycle.legend(loc='center left', bbox_to_anchor=(1, 0.5))
    #         figure_soc_cycle.tight_layout()
    #         figure_soc_cycle.savefig(self.directory / str("SOC_vs_Cycle_" + str(final)+ ".png"))


    #         ax_eo.clear()
    #         ax_eo_cycle.clear()
    #         ax_soc.clear()
    #         ax_soc_cycle.clear()
    #         plt.close()
    #         #plt.show()

            


    # def find_time(self):
    #     #Variables
    # #Global Variables
    #     dir_report=r"C:\Users\josmv1\OneDrive - Cox\Documentos\Programación Python\DataBase_sqlite\NEW_DATABASE_2025\Logs Moba\\" #r and "" for avoiding the unicodeescape error
    #     extension_report=".log"
    #     self.list_report_total=glob.glob(dir_report + "*"+ extension_report) #* is for searching the name report
    #     self.list_report_com15=[]

    #     #COM14 and COM15 reports Discovering 
    #     for report in self.list_report_total: #For the report name
    #         # print('Report: ',report)
    #         # time.sleep(0.1)
    #         if '  COM15.log' in report:
    #             # print('Report: COM15 detected')
    #             self.list_report_com15.append(report)

    #         else:
    #             pass

    #     #WORKING WITH COM15 REPORTS
    #     for report in self.list_report_com15: #For the report name
    #         #Variables that need a reset in each report
    #         self.r_time=[]
    #         self.r_hour=[]
    #         self.data_correct=[]
    #         self.data_set=0

    #         #NAME REPORT OBTAIN
    #         self.name_report=report.split('\\',100)# We put 100 because its a high number that we will return the exactly numbers
    #         self.name_report=self.name_report[len(self.name_report)-1] # for giving the last value of the split vector obtain
    #         print('Name Report:', self.name_report)



    #         #Open report - output time, hour and data (All Vector)
    #         self.r_time ,self.r_hour, self.data_correct =  self.open_report(report) 



    #         print('First Line: ', self.r_time[0], self.r_hour[0])
    #         print('Last Line: ', self.r_time[len(self.r_time)-1], self.r_hour[len(self.r_time)-1])
    #         # #Data DETECTING
    #         # for i in range(len(self.data_correct)):



    # def open_report(self,report):
    #     #variables
    #     line=''
    #     r_time=[]
    #     r_hour=[]
    #     data_correct=[]
    #     #OPEN REPORT
    #     # print('Open report')
    #     file=open(report,'r')
    #     file_read=file.read()
    #     file.close()

    #     for i in range(len(file_read)): #For deleting the header
    #         #print(file_read[i])
    #         #time.sleep(0.1)
    #         if file_read[i] == '[':
    #             file_read=file_read[i:]
    #             break
    #         else:
    #             pass


    #     # print('DataTRANSFORMATION')
    #     #DataTRANSFORMATION IN A LINE
    #     for element in range(len(file_read)): #For working with a  usable content 
            
    #         if file_read[element]!='\n':
    #             line=line+file_read[element]

    #         elif file_read[element]=='\n':
    #             if file_read[element+1]=='[':
    #                 line=line + ' \n'
                    
    #                 #TIMESTAMP and DATA preparation
    #                 r_data=line.split(' ',2)
    #                 #print('data_split: ',r_data)
    #                 r_time.append(r_data[0].replace('[',''))
    #                 #print('Time: ',self.r_time)
    #                 r_hour.append(r_data[1].replace(']',''))
    #                 #print('Hour: ', self.r_hour)
    #                 data_correct.append(r_data[2])
    #                 #print('data: ', self.data_correct)                        
    #                 #time.sleep(1)
                    
    #                 #print('Line: ',line)


    #                 line=''
    #             else:
    #                 pass


    #         else:
    #             pass


    #     # print('END open REPORT')
    #     return r_time, r_hour , data_correct



    def draw_soh(self):
        print('draw_soh_Function')
        plt.clf()
        plt.close()
        # print('Battery SOH R and Battery SOH C')
        date=[]
        date_hour_g=[]
        date_point=[]
        hour=[]
        cell_id=[]
        soh_r=[]
        soh_c=[]
        soh_r_g=[]
        soh_c_g=[]
        #Data getting of cell_parame table.
        instruction= f"SELECT Date, Hour, Cell_ID, New_Battery_SOH_R_percent ,New_Battery_SOH_C_percent  FROM cell_parame" # It can use LIKE for searching a similar parameter in the database
        #intruction is a string with sql format |||  #DESC ordered the list in the
        self.cursor.execute(instruction)
        #fetchall returned all the data selected in the instruction
        #fetchone returned only one data,
        
        for date_b, hour_b,cell_id_b, soh_r_b, soh_c_b in self.cursor.fetchall():
            date.append(date_b)
            hour.append(hour_b)
            cell_id.append(cell_id_b)
            soh_r.append(soh_r_b)
            soh_c.append(soh_c_b)


        #For date and hour conversion and ERROR DETECTION
        point=0
        for i in range(len(date)):

            if len(str(soh_r[i])) >6 or len(str(soh_c[i])) >6:
                #Error in Data soh 
                pass
            else:
                #For the Graphic
                real_time= date[i]+' '+ hour[i]
                date_point.append(point)

                real_time=datetime.strptime(real_time,'%Y-%m-%d %H:%M:%S')
                date_hour_g.append(real_time)
                soh_r_g.append(soh_r[i])
                soh_c_g.append(soh_c[i])

                point=point+1 #for the graphic point

        #Graphic by Date
        plt.figure(figsize=(18, 14))
        plt.plot(date_hour_g,soh_r_g,color='red',label='SOH R',marker='o',linestyle='None')  # 👈 Sin línea, solo puntos
        plt.plot(date_hour_g,soh_c_g,color='blue',label='SOH C',marker='o',linestyle='None')  # 👈 Sin línea, solo puntos

        plt.xlabel('Time')
        plt.ylabel('Data')
        plt.ylim([35.0,100.0])
        plt.xticks(rotation=90)
        plt.title('Time VS SOH R and SOH C')
        plt.grid(True)

        plt.legend(fontsize=16)

        plt.tight_layout()
        plt.savefig(self.directory / "SOH_R_SOH_C_vs_Time.png")
        plt.close()
        # plt.show()

        #Graphic by points
        plt.figure(figsize=(18, 14))
        plt.plot(date_point,soh_r_g,color='red',label='SOH R',marker='o',linestyle='None')  # 👈 Sin línea, solo puntos)
        plt.plot(date_point,soh_c_g,color='blue',label='SOH C',marker='o',linestyle='None')  # 👈 Sin línea, solo puntos)
        plt.xlabel('Cycles')
        plt.ylabel('Data')
        plt.ylim([35.0,100.0])
        # plt.xticks(rotation=90)
        plt.xticks([]) #This is for not showing the point number
        plt.title('Cycles VS SOH R and SOH C')
        plt.grid(True)
        plt.legend(fontsize=16)
        plt.tight_layout()
        # plt.show()

        plt.savefig(self.directory / "SOH_R_SOH_C_vs_Cycles.png")
        plt.close()


        # report_draw= pd.DataFrame({
        # 'Time': self.soh_time_acu,
        # 'SOH_R': self.soh_r_acu,
        # 'SOH_C' :self.soh_c_acu
        # })
        
        # report_draw.to_csv('Data_SOH_R_and_C.csv')       
        # print('DRAW END')


    def draw_c2c_bar(self):
        print('draw_c2c_bar_Function')
        plt.clf()
        plt.close()

        #Variables
        date=[]
        hour=[]
        c_inj=[]
        c_sink=[]
        bar_c2c_cellid_inj=np.zeros(24)
        bar_c2c_cellid_sink=np.zeros(24)


        # Bar graphic creation
        cell_id = np.arange(1,25)

        #Data getting of balance table.
        instruction= f"SELECT Date, Hour, Cell_id_inj, Cell_id_sink FROM balance" # It can use LIKE for searching a similar parameter in the database
        #intruction is a string with sql format |||  #DESC ordered the list in the
        self.cursor.execute(instruction)
        #fetchall returned all the data selected in the instruction
        #fetchone returned only one data,


        for date_b, hour_b, cell_inj_b, cell_sink_b in self.cursor.fetchall():
            date.append(date_b)
            hour.append(hour_b)
            c_inj.append(cell_inj_b)
            c_sink.append(cell_sink_b)




        for i in range(len(date)):

            bar_c2c_cellid_inj[int(c_inj[i])-1]=bar_c2c_cellid_inj[int(c_inj[i])-1] +1
            bar_c2c_cellid_sink[int(c_sink[i])-1]= bar_c2c_cellid_sink[int(c_sink[i])-1] +1


        plt.figure(figsize=(18, 14))
        plt.bar(cell_id,bar_c2c_cellid_inj,color='blue',label='Injected',alpha=0.5)
        plt.bar(cell_id,bar_c2c_cellid_sink,color='Red',label='Sinked',alpha=0.5)

        plt.title('Cell injected and Cell sinked in C2C operations')
        plt.xlabel('Cell ID')
        plt.ylabel('Number')
        plt.xticks(cell_id)  # Mostrar todas las etiquetas (1 a 24)

        plt.grid(axis='y', linestyle='--', alpha=0.5)
        plt.legend(fontsize=16)
        plt.tight_layout()
        # plt.show()
        plt.savefig(self.directory / "Draw_c2c_bar.png")
        plt.close()
   
        print('DRAW c2c END')


    def draw_p2c_bar(self):
        print('draw_p2c_bar_Function')
        plt.close()
        plt.clf()
        #Variables
        date=[]
        hour=[]
        c_inj=[]
        # Bar graphic creation
        cell_id = np.arange(1,25)
        bar_p2c_cellid_inj=np.zeros(24)


        #Data getting of balance table.
        instruction= f"SELECT Date, Hour, Cell_id_inj FROM balance_p2c" # It can use LIKE for searching a similar parameter in the database
        #intruction is a string with sql format |||  #DESC ordered the list in the
        self.cursor.execute(instruction)
        #fetchall returned all the data selected in the instruction
        #fetchone returned only one data,


        for date_b, hour_b, cell_inj_b in self.cursor.fetchall():
            date.append(date_b)
            hour.append(hour_b)
            c_inj.append(cell_inj_b)


        for i in range(len(date)):

            bar_p2c_cellid_inj[int(c_inj[i])-1]= bar_p2c_cellid_inj[int(c_inj[i])-1] +1



        plt.figure(figsize=(18, 14))
        plt.bar(cell_id,bar_p2c_cellid_inj,color='blue',label='Injected',alpha=0.5)

        plt.title('Cell injected in P2C operations')
        plt.xlabel('Cell ID')
        plt.ylabel('Number')
        plt.xticks(cell_id)  # Mostrar todas las etiquetas (1 a 24)

        plt.grid(axis='y', linestyle='--', alpha=0.5)
        plt.legend(fontsize=16)
        plt.tight_layout()
        # plt.show()
        plt.savefig(self.directory / "Draw_p2c_bar.png")

        plt.close()       
        print('DRAW c2c END')

    # #not in use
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








# if __name__=='__main__':
    
#     f=graphic_bms()
#     f.rutine()

