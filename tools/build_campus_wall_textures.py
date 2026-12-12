"""Rectify user-supplied campus photos into wall-only artwork textures.
Run: python tools/build_campus_wall_textures.py [reference_folder]
The original photographs are not copied into the project.
"""
from pathlib import Path
import sys, json
import numpy as np
from PIL import Image, ImageDraw, ImageFont
ROOT = Path(__file__).resolve().parents[1]
SOURCE = Path(sys.argv[1]) if len(sys.argv)>1 else Path('D:/Desktop/院楼图片参考')
OUT = ROOT/'assets/campus_walls'
OUT.mkdir(parents=True,exist_ok=True)
# Corners measured on the 725 x 544 reference view: TL, TR, BR, BL.
RECIPES = {
 'east_alumni': ('东走廊墙1.jpg',[(29,179),(679,177),(679,363),(29,363)],(2560,740)),
 'east_research': ('东走廊墙2 .jpg',[(16,181),(666,182),(667,424),(20,426)],(2560,960)),
 'east_donors': ('东走廊墙3.jpg',[(78,218),(630,222),(631,383),(76,379)],(2560,750)),
 'east_introduction': ('东走廊墙4.jpg',[(161,221),(583,224),(587,369),(157,363)],(2304,800)),
 'east_equipment': ('东走廊墙5.jpg',[(7,142),(725,146),(725,378),(7,373)],(2560,850)),
 'west_management': ('西走廊墙1.jpg',[(45,176),(670,183),(672,397),(45,414)],(2560,960)),
 'west_history': ('西走廊墙2.jpg',[(45,176),(674,185),(678,405),(45,413)],(2560,960)),
 'college_header': ('大厅向东看.jpg',[(173,132),(512,134),(512,167),(172,165)],(2048,190)),
 'east_wall_display': ('大厅向东看.jpg',[(108,175),(300,176),(299,280),(109,278)],(1024,576)),
 'lobby_bulletin_left': ('大厅向北看.jpg',[(113,285),(243,286),(244,346),(113,344)],(1024,470)),
 'lobby_bulletin_right': ('大厅向北看.jpg',[(461,292),(597,294),(596,350),(459,349)],(1024,440)),
 'north_directory': ('大厅向北看.jpg',[(286,240),(429,242),(429,255),(286,253)],(1536,145)),
 'north_awards': ('大厅向北看.jpg',[(482,258),(565,258),(564,286),(482,286)],(768,260)),
 'security_room_plate': ('值班室.jpg',[(16,194),(116,198),(116,254),(17,250)],(512,290)),
 'security_policies': ('值班室.jpg',[(262,232),(371,232),(371,276),(263,276)],(1024,410)),
 'door_room_plate': ('逃生标识2.jpg',[(531,127),(601,128),(601,170),(531,169)],(512,300)),
 'door_notice': ('逃生标识2.jpg',[(333,203),(360,203),(360,231),(333,231)],(384,400)),
 'evacuation_plan': ('逃生标识3.jpg',[(135,38),(201,27),(217,139),(153,149)],(640,1024)),
 'exit_directions': ('逃生标识3.jpg',[(505,308),(585,302),(586,331),(506,339)],(768,288)),
 'exit_overdoor': ('成就大门.jpg',[(344,64),(401,65),(401,91),(344,90)],(512,235)),
 'fire_door_label': ('成就大门.jpg',[(338,169),(399,169),(399,182),(338,182)],(768,155)),
 'lobby_display_case': ('大厅向东看.jpg',[(401,198),(498,198),(498,365),(399,366)],(850,1450)),
 'security_monitor': ('值班室.jpg',[(464,208),(503,204),(503,260),(464,266)],(420,580)),
}
def rectify(photo,corners,size):
 im=Image.open(SOURCE/photo).convert('RGB')
 pts=np.array(corners,dtype=float)*np.array([im.width/725,im.height/544])
 w,h=size; dest=[(0,0),(w,0),(w,h),(0,h)];A=[];B=[]
 for (x,y),(u,v) in zip(dest,pts):
  A.extend([[x,y,1,0,0,0,-u*x,-u*y],[0,0,0,x,y,1,-v*x,-v*y]]);B.extend([u,v])
 coef=np.linalg.solve(np.array(A),np.array(B))
 return im.transform(size,Image.Transform.PERSPECTIVE,coef,Image.Resampling.BICUBIC)
def main():
 for name,(photo,pts,size) in RECIPES.items():
  im=rectify(photo,pts,size)
  if name=='east_alumni':
   # Remove the photographed white wall, retaining only the hexagon mosaic.
   im=im.convert('RGBA');a=np.array(im);rgb=a[:,:,:3].astype(float)
   # Tiles are darker or more chromatic than the surrounding white wall.
   luminance=rgb.mean(2);chroma=rgb.max(2)-rgb.min(2)
   alpha=np.clip(np.maximum((170-luminance)/24,(chroma-22)/16),0,1)
   # Avoid softly lit wall edge leakage.
   alpha[:12]=0;alpha[-12:]=0;alpha[:,:12]=0;alpha[:,-12:]=0
   a[:,:,3]=(alpha*255).astype('uint8');im=Image.fromarray(a)
  im.save(OUT/(name+'.png'),optimize=True)
 (OUT/'sources.json').write_text(json.dumps({k:{'photo':v[0],'corners':v[1],'size':v[2]} for k,v in RECIPES.items()},ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
 print('Generated',len(RECIPES),'wall textures')
if __name__=='__main__':main()
