#ifndef BARD_HYBRID_20_H
#define BARD_HYBRID_20_H
#include <stdint.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
/* External portable ABI. FP16 arrays carry IEEE-754 binary16 bit patterns;
 * use little-endian files and alignment >=2. FP32 outputs in caller memory.
 * Span offsets and lengths are in FP16 elements, NOT bytes. */
typedef struct { uint32_t vocab, context, width, layers, query_heads, kv_heads; float theta; } BardConfig;
typedef struct { uint64_t offset, values; } BardSpan;
typedef struct { uint32_t start,end,role; } BardSlot;
uint32_t bard_abi_version(void);
int64_t bard_grammar_json(const uint8_t*,size_t,uint8_t*,size_t);
int32_t bard_backbone_step(const BardConfig*,const uint16_t*,size_t,const BardSpan*,size_t,uint32_t,size_t,size_t,uint16_t*,uint16_t*,size_t,float*,float*,float*);
int32_t bard_finalize(const BardConfig*,const uint16_t*,size_t,const BardSpan*,size_t,const float*,float*,float*);
int32_t bard_writer(const uint16_t*,size_t,const BardSpan*,size_t,const float*,float*);
int32_t bard_cross(const uint16_t*,size_t,const BardSpan*,size_t,const float*,const float*,size_t,float*);
int32_t bard_length(const uint16_t*,size_t,const BardSpan*,size_t,const float*,const float*,size_t,float*);
int32_t bard_selector(const uint16_t*,size_t,const BardSpan*,size_t,const float*,const float*,const float*,const float*,float*);
int32_t bard_tri_state(const uint16_t*,size_t,const BardSpan*,size_t,const float*,const float*,const float*,float*);
int32_t bard_reader(const uint16_t*,size_t,const BardSpan*,size_t,const uint16_t*,const float*,const float*,const float*,const float*,const uint8_t*,const uint32_t*,size_t,float*,float*,float*);
int32_t bard_candidate_repr(const uint16_t*,size_t,size_t,const uint32_t*,size_t,float*);
int32_t bard_kind_add(const uint16_t*,size_t,const float*,const uint32_t*,size_t,float*);
int32_t bard_mean_rows(const float*,size_t,size_t,float*);
int32_t bard_softmax(float*,size_t);
int32_t bard_prefix_next(const uint32_t*,size_t,const uint32_t*,size_t,uint32_t*);
int32_t bard_obligations(const uint8_t*,size_t,const uint8_t*,size_t,uint32_t,uint32_t,const BardSlot*,size_t,float*);
int32_t bard_typed_search(const uint32_t*,uint32_t,uint32_t,float*);
#ifdef __cplusplus
}
#endif
#endif
