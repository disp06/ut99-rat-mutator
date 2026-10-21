// Dump skinned mesh + per-frame bone matrices from an FBX for offline baking.
// usage: fbxdump file.fbx outdir meshname
#include "ufbx.h"
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
static void wmat(FILE*f, ufbx_matrix m){ float a[12]; for(int c=0;c<4;c++) for(int r=0;r<3;r++) a[c*3+r]=(float)m.cols[c].v[r]; fwrite(a,4,12,f);}
int main(int argc,char**argv){
  ufbx_load_opts o={0}; o.target_axes=ufbx_axes_right_handed_z_up; o.target_unit_meters=0.01f;
  ufbx_error e; ufbx_scene*s=ufbx_load_file(argv[1],&o,&e); if(!s){fprintf(stderr,"%s\n",e.description.data);return 1;}
  char p[512]; ufbx_mesh*m=NULL;
  for(size_t i=0;i<s->meshes.count;i++) if(!strcmp(s->meshes.data[i]->name.data,argv[3])) m=s->meshes.data[i];
  if(!m){fprintf(stderr,"no mesh\n");return 1;}
  ufbx_node*mn=m->instances.data[0];
  // bones list (all nodes)
  snprintf(p,512,"%s/nodes.txt",argv[2]); FILE*f=fopen(p,"w");
  for(size_t i=0;i<s->nodes.count;i++){ufbx_node*n=s->nodes.data[i]; fprintf(f,"%zu %d %s\n",i, n->parent? (int)n->parent->typed_id:-1, n->name.data);} fclose(f);
  // triangles
  snprintf(p,512,"%s/tris.bin",argv[2]); f=fopen(p,"wb");
  uint32_t tri[64*3]; int ntri=0;
  for(size_t fi=0;fi<m->faces.count;fi++){ ufbx_face fc=m->faces.data[fi];
    uint32_t nt=ufbx_triangulate_face(tri,64*3,m,fc);
    int mat = m->face_material.count? m->face_material.data[fi]:0;
    for(uint32_t t=0;t<nt;t++){ for(int k=0;k<3;k++){ uint32_t ix=tri[t*3+k]; int32_t v=m->vertex_indices.data[ix]; ufbx_vec2 uv=ufbx_get_vertex_vec2(&m->vertex_uv,ix);
        float u=(float)uv.x, vv=(float)uv.y; fwrite(&v,4,1,f); fwrite(&u,4,1,f); fwrite(&vv,4,1,f);} fwrite(&mat,4,1,f); ntri++; } }
  fclose(f);
  // vertices (geometry space) + weights
  snprintf(p,512,"%s/verts.bin",argv[2]); f=fopen(p,"wb");
  for(size_t v=0;v<m->num_vertices;v++){ float a[3]={(float)m->vertices.data[v].x,(float)m->vertices.data[v].y,(float)m->vertices.data[v].z}; fwrite(a,4,3,f);} fclose(f);
  ufbx_skin_deformer*sk=m->skin_deformers.data[0];
  snprintf(p,512,"%s/weights.txt",argv[2]); f=fopen(p,"w");
  for(size_t v=0;v<m->num_vertices;v++){ ufbx_skin_vertex sv=sk->vertices.data[v]; fprintf(f,"%u",sv.num_weights);
    for(uint32_t w=0;w<sv.num_weights;w++){ ufbx_skin_weight sw=sk->weights.data[sv.weight_begin+w]; fprintf(f," %u %.6f",sw.cluster_index,sw.weight);} fprintf(f,"\n");} fclose(f);
  snprintf(p,512,"%s/clusters.bin",argv[2]); f=fopen(p,"wb");
  for(size_t c=0;c<sk->clusters.count;c++){ ufbx_skin_cluster*cl=sk->clusters.data[c]; int32_t bi=cl->bone_node? (int32_t)cl->bone_node->typed_id:-1; fwrite(&bi,4,1,f); wmat(f,cl->geometry_to_bone);} fclose(f);
  printf("tris %d verts %zu clusters %zu nodes %zu skinmethod %d\n",ntri,m->num_vertices,sk->clusters.count,s->nodes.count,(int)sk->skinning_method);
  // frames: for each stack sample at 30fps; write node_to_world for all nodes
  snprintf(p,512,"%s/frames.bin",argv[2]); f=fopen(p,"wb"); FILE*fi=fopen(strcat(strcpy(malloc(600),argv[2]),"/frames.txt"),"w");
  for(size_t a=0;a<s->anim_stacks.count;a++){ ufbx_anim_stack*st=s->anim_stacks.data[a];
    int nf=(int)((st->time_end-st->time_begin)*30.0+0.5)+1;
    for(int k=0;k<nf;k++){ double t=st->time_begin+k/30.0; if(t>st->time_end)t=st->time_end;
      ufbx_scene*es=ufbx_evaluate_scene(s,st->anim,t,NULL,NULL);
      for(size_t i=0;i<es->nodes.count;i++) wmat(f,es->nodes.data[i]->node_to_world);
      fprintf(fi,"%s %d %f\n",st->name.data,k,t);
      ufbx_free_scene(es);} }
  fclose(f); fclose(fi);
  // mesh node world + bind
  snprintf(p,512,"%s/meshnode.bin",argv[2]); f=fopen(p,"wb"); wmat(f,mn->geometry_to_world); fclose(f);
  return 0;}
