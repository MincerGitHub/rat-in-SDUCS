import { NodeIO } from '@gltf-transform/core';
import { simplify, weld, prune, dedup, textureCompress } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';
import path from 'node:path';
import fs from 'node:fs';
const root=process.argv[2] || process.cwd();
const io=new NodeIO();
await MeshoptSimplifier.ready;
for(const spec of [
 {source:'assets/models/\u9ed1\u8272\u6905\u5b50/\u9ed1\u8272\u6905\u5b50-\u9ad8\u6a21.glb',output:'assets/models/computer_lab/black_chair_game.glb',ratio:0.08,error:0.008},
 {source:'assets/models/\u5b9e\u9a8c\u5ba4\u684c/20261207145127_1b1d4a08.glb',output:'assets/models/computer_lab/lab_desk_game.glb',ratio:0.28,error:0.003}
]){
 const doc=await io.read(path.join(root,spec.source));
 const count=()=>doc.getRoot().listMeshes().reduce((sum,m)=>sum+m.listPrimitives().reduce((n,p)=>n+p.getIndices().getCount()/3,0),0);
 const before=count();
 await doc.transform(weld(),simplify({simplifier:MeshoptSimplifier,ratio:spec.ratio,error:spec.error}),prune(),dedup(),textureCompress({encoder:sharp,resize:[1024,1024]}));
 const output=path.join(root,spec.output);
 fs.mkdirSync(path.dirname(output),{recursive:true});
 await io.write(output,doc);
 console.log(JSON.stringify({source:spec.source,output:spec.output,triangles_before:before,triangles_after:count(),bytes:fs.statSync(output).size}));
}
