//! One Rust archive owns all engines, including the existing OCR C ABI.
pub use ocrus_ffi::*;
use serde::Deserialize;
use std::ffi::{CStr, CString, c_char};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::sync::{
    Arc, Mutex, OnceLock,
    atomic::{AtomicBool, Ordering},
};
#[cfg(test)]
use std::time::Duration;

/// The only supported job kind: collect AI usage through ai-usage.
const USAGE: u32 = 1;
static USAGE_BUSY: AtomicBool = AtomicBool::new(false);
static RUNTIME: OnceLock<tokio::runtime::Runtime> = OnceLock::new();

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Request {
    #[serde(default)]
    refresh: bool,
}
struct State {
    cancelled: AtomicBool,
    result: Mutex<Option<String>>,
    taken: AtomicBool,
}
pub struct IgniteroJob {
    state: Arc<State>,
}
struct BusyGuard(&'static AtomicBool);
impl Drop for BusyGuard {
    fn drop(&mut self) {
        self.0.store(false, Ordering::Release);
    }
}

fn busy_flag(kind: u32) -> Option<&'static AtomicBool> {
    match kind {
        USAGE => Some(&USAGE_BUSY),
        _ => None,
    }
}
fn cancelled(state: &State) -> bool {
    state.cancelled.load(Ordering::Relaxed)
}
fn collect_usage(request: Request, state: &State) -> Result<serde_json::Value, String> {
    if cancelled(state) {
        return Err("処理を中止しました。".into());
    }
    let runtime = if let Some(runtime) = RUNTIME.get() {
        runtime
    } else {
        let candidate = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(4)
            .enable_all()
            .build()
            .map_err(|e| e.to_string())?;
        let _ = RUNTIME.set(candidate);
        RUNTIME
            .get()
            .ok_or("利用枠の取得を開始できませんでした。")?
    };
    // Do not drop collection mid-refresh/cache write on user cancellation.
    // The provider/lock deadlines remain owned by ai-usage; retain busy until
    // collection has finished, then discard a cancelled result.
    runtime.block_on(finish_collection(state, async {
        ai_usage::embedding::collect(ai_usage::embedding::CollectOptions {
            refresh: request.refresh,
            ..Default::default()
        })
        .await
        .map_err(|e| format!("{e:#}"))
        .and_then(|v| serde_json::to_value(v).map_err(|e| e.to_string()))
    }))
}

async fn finish_collection<T>(
    state: &State,
    work: impl std::future::Future<Output = Result<T, String>>,
) -> Result<T, String> {
    let result = work.await?;
    if cancelled(state) {
        return Err("処理を中止しました。".into());
    }
    Ok(result)
}

/// Runs `work` on its own thread and keeps the result envelope until it is polled.
/// `guard` releases the busy flag only after `work` has returned.
fn spawn_worker(
    kind: u32,
    guard: BusyGuard,
    work: impl FnOnce(&State) -> Result<serde_json::Value, String> + Send + 'static,
) -> Result<*mut IgniteroJob, String> {
    let state = Arc::new(State {
        cancelled: AtomicBool::new(false),
        result: Mutex::new(None),
        taken: AtomicBool::new(false),
    });
    let worker = state.clone();
    std::thread::Builder::new()
        .name(format!("ignitero-tool-{kind}"))
        .spawn(move || {
            let _guard = guard;
            let result = catch_unwind(AssertUnwindSafe(|| work(&worker))).unwrap_or_else(|_| {
                Err("処理中にエラーが発生しました。もう一度お試しください。".into())
            });
            let envelope = match result {
                Ok(data) => serde_json::json!({"schema_version":1,"data":data}),
                Err(error) => serde_json::json!({"schema_version":1,"error":error}),
            };
            *worker
                .result
                .lock()
                .unwrap_or_else(std::sync::PoisonError::into_inner) = Some(envelope.to_string());
        })
        .map_err(|e| e.to_string())?;
    Ok(Box::into_raw(Box::new(IgniteroJob { state })))
}

fn message(text: String) -> *mut c_char {
    CString::new(text.replace('\0', "�"))
        .expect("NUL removed")
        .into_raw()
}

/// # Safety
/// Pointers must follow the ownership and validity contract in ignitero_tools.h.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ignitero_job_start(
    kind: u32,
    request: *const c_char,
    out_status: *mut i32,
    out_error: *mut *mut c_char,
) -> *mut IgniteroJob {
    if out_error.is_null() || out_status.is_null() {
        return std::ptr::null_mut();
    }
    unsafe {
        *out_error = std::ptr::null_mut();
        *out_status = 1;
    }
    let result = catch_unwind(AssertUnwindSafe(|| -> Result<*mut IgniteroJob, String> {
        if request.is_null() {
            return Err("要求がありません。".into());
        }
        let text = unsafe { CStr::from_ptr(request) }
            .to_str()
            .map_err(|_| "要求の文字コードが不正です。")?;
        if text.len() > 16_384 {
            return Err("要求が長すぎます。".into());
        }
        let busy = busy_flag(kind).ok_or("未対応の処理です。")?;
        let request: Request = serde_json::from_str(text).map_err(|_| "要求の形式が不正です。")?;
        if busy
            .compare_exchange(false, true, Ordering::AcqRel, Ordering::Acquire)
            .is_err()
        {
            unsafe {
                *out_status = 2;
            }
            return Err("前の処理を終了しています。少し待ってからもう一度お試しください。".into());
        }
        spawn_worker(kind, BusyGuard(busy), move |state| {
            collect_usage(request, state)
        })
    }));
    match result {
        Ok(Ok(job)) => {
            unsafe {
                *out_status = 0;
            }
            job
        }
        Ok(Err(error)) => {
            unsafe {
                *out_error = message(error);
            }
            std::ptr::null_mut()
        }
        Err(_) => {
            unsafe {
                *out_error = message("処理を開始できませんでした。".into());
            }
            std::ptr::null_mut()
        }
    }
}

/// # Safety
/// job must be live, out_json writable, and polling serialized.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ignitero_job_poll(
    job: *mut IgniteroJob,
    out_json: *mut *mut c_char,
) -> i32 {
    if job.is_null() || out_json.is_null() {
        return -1;
    }
    unsafe {
        *out_json = std::ptr::null_mut();
    }
    catch_unwind(AssertUnwindSafe(|| {
        let state = unsafe { &(*job).state };
        if state.taken.load(Ordering::Relaxed) {
            return -1;
        }
        let mut result = state
            .result
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        if let Some(text) = result.take() {
            state.taken.store(true, Ordering::Relaxed);
            unsafe {
                *out_json = message(text);
            }
            1
        } else {
            0
        }
    }))
    .unwrap_or(-1)
}
/// # Safety
/// job must be live until this call returns (NULL is accepted).
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ignitero_job_cancel(job: *mut IgniteroJob) {
    if let Some(job) = unsafe { job.as_ref() } {
        job.state.cancelled.store(true, Ordering::Relaxed);
    }
}
/// # Safety
/// Free one owned handle once, after all calls using it have returned.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ignitero_job_free(job: *mut IgniteroJob) {
    if !job.is_null() {
        unsafe {
            ignitero_job_cancel(job);
            drop(Box::from_raw(job));
        }
    }
}
/// # Safety
/// value must be NULL or a live string returned by this ABI, freed exactly once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ignitero_string_free(value: *mut c_char) {
    if !value.is_null() {
        unsafe {
            drop(CString::from_raw(value));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn shared_usage_fixture_preserves_missing_and_zero_percentages() {
        let value: serde_json::Value = serde_json::from_str(include_str!(
            "../../../Tests/IgniteroCoreTests/Fixtures/EmbeddedTools.json"
        ))
        .unwrap();
        assert_eq!(value["schema_version"], 1);
        let report: ai_usage::report::Report =
            serde_json::from_value(value["data"]["report"].clone()).unwrap();
        let roundtrip = serde_json::to_value(report).unwrap();
        assert_eq!(roundtrip["accounts"][0]["five_hour"]["used_percent"], 0.0);
        assert!(roundtrip["accounts"][0]["weekly"]["used_percent"].is_null());
        assert_eq!(roundtrip["accounts"][1]["ok"], false);
    }
    #[test]
    fn worker_errors_are_structured_and_results_are_taken_once() {
        // A flag of its own keeps this test independent of USAGE_BUSY.
        static BUSY: AtomicBool = AtomicBool::new(true);
        let job = spawn_worker(USAGE, BusyGuard(&BUSY), |_| Err("backend failed".into())).unwrap();
        let deadline = std::time::Instant::now() + Duration::from_secs(5);
        let mut output = std::ptr::null_mut();
        while unsafe { ignitero_job_poll(job, &mut output) } == 0 {
            assert!(std::time::Instant::now() < deadline);
            std::thread::sleep(Duration::from_millis(5));
        }
        let value: serde_json::Value =
            serde_json::from_str(unsafe { CStr::from_ptr(output) }.to_str().unwrap()).unwrap();
        assert_eq!(value["schema_version"], 1);
        assert_eq!(value["error"], "backend failed");
        assert!(value.get("data").is_none());
        unsafe {
            ignitero_string_free(output);
            assert_eq!(ignitero_job_poll(job, &mut output), -1);
            assert!(output.is_null());
            ignitero_job_cancel(job);
            ignitero_job_free(job);
        }
        // The worker publishes the result before it returns and drops its guard, and
        // freeing the handle does not join it, so the flag may clear a little later.
        let release_deadline = std::time::Instant::now() + Duration::from_secs(5);
        while BUSY.load(Ordering::Acquire) {
            assert!(
                std::time::Instant::now() < release_deadline,
                "worker did not release busy"
            );
            std::thread::sleep(Duration::from_millis(1));
        }
    }
    #[test]
    fn cancellation_finishes_collection_before_releasing_its_result() {
        let runtime = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap();
        let state = State {
            cancelled: AtomicBool::new(false),
            result: Mutex::new(None),
            taken: AtomicBool::new(false),
        };
        let finished = AtomicBool::new(false);
        runtime.block_on(async {
            let (send, receive) = tokio::sync::oneshot::channel::<()>();
            let work = async {
                receive.await.unwrap();
                finished.store(true, Ordering::Relaxed);
                Ok(())
            };
            let stop = async {
                state.cancelled.store(true, Ordering::Relaxed);
                send.send(()).unwrap();
            };
            let (result, _) = tokio::join!(finish_collection(&state, work), stop);
            assert!(result.is_err());
            assert!(finished.load(Ordering::Relaxed));
        });
    }
    #[test]
    fn busy_has_a_distinct_start_status() {
        assert!(!USAGE_BUSY.swap(true, Ordering::AcqRel));
        let _guard = BusyGuard(&USAGE_BUSY);
        let request = CString::new("{}").unwrap();
        let mut status = 0;
        let mut error = std::ptr::null_mut();
        let job = unsafe { ignitero_job_start(USAGE, request.as_ptr(), &mut status, &mut error) };
        assert!(job.is_null());
        assert_eq!(status, 2);
        unsafe {
            ignitero_string_free(error);
        }
    }
    #[test]
    fn invalid_request_never_starts_a_worker() {
        for (kind, text) in [
            (9, "{}"),
            (USAGE, "invalid"),
            // Kind 2 was the removed Markdown fetch; its requests are now unsupported.
            (2, r#"{"url":"https://example.com"}"#),
            (USAGE, r#"{"url":"https://example.com"}"#),
            (USAGE, "{\"unexpected\":true}"),
        ] {
            let text = CString::new(text).unwrap();
            let mut status = 0;
            let mut error = std::ptr::null_mut();
            let job = unsafe { ignitero_job_start(kind, text.as_ptr(), &mut status, &mut error) };
            assert!(job.is_null());
            assert_eq!(status, 1);
            assert!(!error.is_null());
            unsafe {
                ignitero_string_free(error);
            }
        }
        assert_eq!(ignitero_job_busy(2), -1);
    }
}

/// Whether a previous worker of this kind is still releasing its resources.
#[unsafe(no_mangle)]
pub extern "C" fn ignitero_job_busy(kind: u32) -> i32 {
    busy_flag(kind).map_or(-1, |busy| i32::from(busy.load(Ordering::Acquire)))
}
