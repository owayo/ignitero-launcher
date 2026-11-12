#ifndef IGNITERO_TOOLS_H
#define IGNITERO_TOOLS_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct IgniteroJob IgniteroJob;
/* 版 1: kind 1 = {"refresh":false}（AI 利用枠）。ほかの種別は不正な要求として拒否する。
   UTF-8 文字列は NUL 終端とする。out_error は非 NULL とし、初期値を NULL にする。
   out_status は必須。0 は開始、1 は不正な要求・エラー、2 は処理中を表す。
   各種別で同時実行できる処理は 1 つ。この ABI に認証情報は渡さない。 */
IgniteroJob *ignitero_job_start(uint32_t kind, const char *request, int32_t *out_status, char **out_error);
/* 0 は未完了、1 は完了（out_json に所有権付きの UTF-8 JSON）、-1 は不正・取得済み。
   JSON 形式: {"schema_version":1,"data":...} または {"schema_version":1,"error":...}。
   同じハンドルへのポーリング・結果取得は直列実行すること。 */
int32_t ignitero_job_poll(IgniteroJob *job, char **out_json);
/* 同種別の前回処理が終了中なら 1、それ以外は 0、未知の種別なら -1 を返す。 */
int32_t ignitero_job_busy(uint32_t kind);
/* cancel はハンドルが有効な間、別スレッドから呼び出せる。free はキャンセル後、
   ワーカーの終了を待たずに戻る。全 poll/cancel 呼び出しが戻った後、一度だけ解放すること。 */
void ignitero_job_cancel(IgniteroJob *job);
void ignitero_job_free(IgniteroJob *job);
void ignitero_string_free(char *value);
#ifdef __cplusplus
}
#endif
#endif
