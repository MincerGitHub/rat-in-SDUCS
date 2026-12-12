"""Place rectified campus artwork on the corresponding existing walls."""
from pathlib import Path
import json, math, re
from PIL import Image,ImageDraw,ImageFont
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/campus_walls'
def make_plate(key,number,title):
 im=Image.new('RGB',(768,384),(232,232,219));d=ImageDraw.Draw(im)
 font='C:/Windows/Fonts/msyh.ttc'
 d.rectangle((8,8,760,376),outline=(100,102,95),width=6)
 d.rectangle((14,14,754,102),fill=(88,41,37))
 d.text((32,29),'山东大学计算机科学与技术学院',font=ImageFont.truetype(font,27),fill=(245,237,210))
 d.text((745,27),number,font=ImageFont.truetype(font,43),fill='white',anchor='ra')
 d.text((35,149),title,font=ImageFont.truetype(font,44),fill=(35,35,31))
 d.text((35,235),number+'   Computer Science',font=ImageFont.truetype(font,27),fill=(75,75,67))
 im.save(OUT/(key+'.png'),optimize=True)
def make_exit_emission_masks():
 # Only the lit pictogram and arrows emit; the metal housing stays dark.
 for key in ('exit_directions','exit_overdoor'):
  rgb=np.asarray(Image.open(OUT/(key+'.png')).convert('RGB')).astype(float)
  r,g,b=rgb[:,:,0],rgb[:,:,1],rgb[:,:,2]
  lit=((g>r*1.08)&(g>100))|((g>225)&(r>180)&(b>180))
  mask=np.zeros_like(rgb)
  mask[lit]=rgb[lit]
  Image.fromarray(mask.astype('uint8')).save(OUT/(key+'_emission.png'),optimize=True)

materials={};resources=[];subresources=[];nodes=[];manifest=[]
def material(key,emissive=False,alpha=False):
 cache=(key,emissive,alpha)
 if cache in materials:return materials[cache]
 i=len(materials);mid='M'+str(i);tid='T'+str(i)
 resources.append('[ext_resource type="Texture2D" path="res://assets/campus_walls/'+key+'.png" id="'+tid+'"]')
 props='shading_mode = 0\nalbedo_texture = ExtResource("'+tid+'")\nroughness = 0.94\n'
 if emissive:
  eid='E'+str(i)
  resources.append('[ext_resource type="Texture2D" path="res://assets/campus_walls/'+key+'_emission.png" id="'+eid+'"]')
  props+='emission_enabled = true\nemission_texture = ExtResource("'+eid+'")\nemission = Color(1, 1, 1, 1)\nemission_energy_multiplier = 1.25\n'
 if alpha:props+='transparency = 1\n'
 subresources.append('[sub_resource type="StandardMaterial3D" id="'+mid+'"]\n'+props)
 materials[cache]=mid;return mid
def add(name,key,pos,size,yaw=0,group='EastCorridor',emissive=False,alpha=False,depth=.025):
 mid=material(key,emissive,alpha);mesh='Q'+str(len(manifest));frame='F'+str(len(manifest));rot=yaw*math.pi/180
 subresources.append(f'[sub_resource type="QuadMesh" id="{mesh}"]\nsize = Vector2({size[0]}, {size[1]})\nmaterial = SubResource("{mid}")\n')
 nodes.append(f'[node name="{name}" type="Node3D" parent="{group}"]\nposition = Vector3({pos[0]}, {pos[1]}, {pos[2]})\nrotation = Vector3(0, {rot}, 0)\n')
 if not alpha:
  subresources.append(f'[sub_resource type="BoxMesh" id="{frame}"]\nsize = Vector3({size[0]+.035}, {size[1]+.035}, {depth})\nmaterial = SubResource("{'ExitHousing' if emissive else 'Frame'}")\n')
  nodes.append(f'[node name="Backing" type="MeshInstance3D" parent="{group}/{name}"]\nposition = Vector3(0, 0, {-depth/2-.001})\nmesh = SubResource("{frame}")\ncast_shadow = 0\n')
 nodes.append(f'[node name="Artwork" type="MeshInstance3D" parent="{group}/{name}"]\nmesh = SubResource("{mesh}")\ncast_shadow = 0\n')
 manifest.append(dict(node=group+'/'+name,texture=key,position=pos,size=size,yaw=yaw))
def main():
 make_exit_emission_masks()
 subresources.append('[sub_resource type="StandardMaterial3D" id="ExitHousing"]\nalbedo_color = Color(0.34, 0.36, 0.33, 1)\nmetallic = 0.55\nroughness = 0.48\n')
 subresources.append('[sub_resource type="StandardMaterial3D" id="Frame"]\nalbedo_color = Color(0.62, 0.63, 0.60, 1)\nmetallic = 0.15\nroughness = 0.75\n')
 add('CollegeIntroduction','east_introduction',(16.7,2.10,-3.915),(7.0,2.43))
 add('DonorRecognition','east_donors',(24.5,2.08,-3.915),(7.3,2.14))
 add('AlumniMosaic','east_alumni',(37.9,2.12,-3.915),(9.5,2.75),alpha=True)
 add('ResearchAchievements','east_research',(22.27,1.95,5.265),(10.2,2.72),180)
 add('EquipmentAndOrganization','east_equipment',(38.46,1.95,5.265),(8.5,2.82),180)
 add('ManagementAndHonors','west_management',(-23.14,1.95,5.265),(9.8,2.75),180,'WestCorridor')
 add('HistoricalDevelopment','west_history',(-39.07,1.95,5.265),(8.6,2.65),180,'WestCorridor')
 # Lobby east wall faces west; its long axis follows the z direction.
 add('CollegeName','college_header',(9.582,3.21,10.85),(7.55,.70),-90,'Lobby')
 add('CollegeTV','east_wall_display',(9.565,2.03,8.30),(3.25,1.83),-90,'Lobby',depth=.10)
 add('HonorDisplayCase','lobby_display_case',(9.55,1.53,13.15),(1.42,2.42),-90,'Lobby',depth=.08)
 add('LobbyLeftBulletins','lobby_bulletin_left',(-3.9,1.85,-3.915),(2.9,1.33),0,'Lobby')
 add('LobbyRightBulletins','lobby_bulletin_right',(3.8,1.85,-3.915),(2.9,1.25),0,'Lobby')
 add('NorthWayfinding','north_directory',(0,2.95,-3.915),(3.2,.30),0,'Lobby')
 add('NorthAwards','north_awards',(7.0,2.65,-3.915),(2.35,.79),0,'Lobby')
 add('DutyRoomPlate','security_room_plate',(-5.395,2.0,5.98),(.50,.28),90,'DutyRoom')
 add('DutyRoomPolicies','security_policies',(-9.55,2.20,5.53),(1.4,.56),0,'DutyRoom')
 add('DutyRoomMonitor','east_wall_display',(-5.66,2.3,9.4),(.75,.43),-90,'DutyRoom',depth=.06)
 add('DutyEvacuationPlan','evacuation_plan',(-5.395,1.45,5.98),(.34,.54),90,'DutyRoom')
 # Shared green signs and door labels follow each wooden doorway's orientation.
 text=(ROOT/'scenes/levels/prototype_geometry.tscn').read_text(encoding='utf-8',newline='\n')
 doors={}
 for m in re.finditer(r'^\[node name="([^"]+)" type="Node3D" parent="WoodDoors"[^\n]*\n(.*?)(?=^\[|\Z)',text,re.M|re.S):
  t=re.search(r'transform = Transform3D\((.*?)\)',m.group(2))
  if t:doors[m.group(1)]=[float(x) for x in t.group(1).split(',')]
 targets={'WoodDoor_00':('113–115','教室'),'WoodDoor_02':('120','实验室'),'WoodDoor_03':('124','实验室'),'WoodDoor_05':('125–127','教室'),
 'WoodDoor_15':('104–106','实验室'),'WoodDoor_16':('108','实验室'),'WoodDoor_17':('110','实验室'),'WoodDoor_18':('112','实验室'),
 'WoodDoor_19':('126','教室'),'WoodDoor_20':('128','教室'),'WoodDoor_21':('130','教室'),'WoodDoor_22':('132','教室')}
 for index,(name,(number,title)) in enumerate(targets.items()):
  if name not in doors:continue
  transform=doors[name];x,y,z=transform[-3:];south=z>0;sgn=-1 if south else 1;yaw=180 if south else 0
  # West-wing lab signs are being rebuilt by the teammate; keep east signs only.
  if x < 0 or name in {'WoodDoor_03', 'WoodDoor_19'}:continue
  zface=5.265 if south else -3.915;xp=x+sgn*1.15
  plate='room_'+str(index);make_plate(plate,number,title)
  add(name+'Plate',plate,(xp,2.02,zface),(.48,.24),yaw,'DoorSigns')
  add(name+'Exit','exit_directions',(xp,.57,zface),(.44,.165),yaw,'ExitSigns',emissive=True)
  if index in [0,2,4,7,9,11]:
   add(name+'Plan','evacuation_plan',(xp,1.35,zface),(.27,.43),yaw,'ExitSigns')
 # Restore only the two photographed west-wing indicators; plates remain handed off.
 # Facing the south wall: room 104 has its sign on the left, room 110 on the right.
 for name,offset in [('WoodDoor_15',1.65),('WoodDoor_17',-1.484505)]:
  if name in doors:
   x=doors[name][-3]
   add(name+'Exit','exit_directions',(x+offset,.57,5.265),(.44,.165),180,'ExitSigns',emissive=True,depth=.035)
 add('WestLowExit','exit_directions',(-10.65,.56,5.265),(.44,.165),180,'ExitSigns',emissive=True,depth=.035)
 # Entrance sign hangs above existing glass; do not texture over the glass itself.
 add('MainEntranceExit','exit_overdoor',(.82,3.60,16.71),(.65,.30),180,'ExitSigns',emissive=True)
 # Two slim metal hangers run from the sign's top edge to the existing ceiling.
 subresources.append('[sub_resource type="BoxMesh" id="ExitHanger"]\nsize = Vector3(0.009, 0.23, 0.009)\nmaterial = SubResource("ExitHousing")\n')
 for index,x in enumerate([-.24,.24]):
  nodes.append(f'[node name="Hanger{index+1}" type="MeshInstance3D" parent="ExitSigns/MainEntranceExit"]\nposition = Vector3({x}, 0.265, -0.012)\nmesh = SubResource("ExitHanger")\ncast_shadow = 0\n')
 add('MainEntranceDoorLabel','fire_door_label',(.82,2.65,16.71),(.62,.125),180,'ExitSigns')
 add('LobbyLowExit','exit_directions',(9.58,.56,7.0),(.44,.165),-90,'ExitSigns',emissive=True)
 groups=['Lobby','EastCorridor','WestCorridor','DutyRoom','DoorSigns','ExitSigns']
 header='[gd_scene format=3]\n\n'+'\n'.join(resources)+'\n\n'+'\n'.join(subresources)
 header+='\n[node name="CampusWallDetails" type="Node3D"]\n\n'
 header+='\n'.join(f'[node name="{g}" type="Node3D" parent="."]\n' for g in groups)+'\n'
 (ROOT/'scenes/levels/campus_wall_details.tscn').write_text(header+'\n'.join(nodes),encoding='utf-8',newline='\n')
 (OUT/'placement.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8',newline='\n')
 print('Placed',len(manifest),'wall features')
if __name__=='__main__':main()
