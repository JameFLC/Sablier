package tracy

import "core:c"

// NOTE(oskar): You need to recompile the client library with the same value if you change these.
TRACY_MANUAL_LIFETIME :: #config(TRACY_MANUAL_LIFETIME, false)
TRACY_FIBERS          :: #config(TRACY_FIBERS, false)
TRACY_ENABLE          :: #config(TRACY_ENABLE, false)

// NOTE(oskar): Opaque
__tracy_lockable_context_data        :: struct {}
__tracy_shared_lockable_context_data :: struct {}

TracyPlotFormatEnum :: enum i32 {
	Number,
	Memory,
	Percentage,
	Watt,
}

TracyMessageSeverity :: enum i32 {
	Trace,   // Broadly track variable states and events in the software program.
	Debug,   // Describes variable states and details about specific internal events in the software, that are useful for investigations.
	Info,    // Describes normal events, which inform on the expected progress and state of your software.
	Warning, // Describes potentially dangerous situations caused by unexpected events and states.
	Error,   // Describes the occurance of unexpected behavior. Does not interrupt the execution of the software.
	Fatal,   // Describes a critical event that will lead to a software failure/crash.
};

___tracy_source_location_data :: struct {
	name:     cstring,
	function: cstring,
	file:     cstring,
	line:     u32,
	color:    u32,
}

___tracy_c_zone_context :: struct {
	id:     u32,
	active: b32,
}

___tracy_gpu_time_data :: struct {
	gpuTime:  i64,
	queryId:  u16,
	_context: u8,
}

___tracy_gpu_zone_begin_data :: struct {
	srcloc:   u64,
	queryId:  u16,
	_context: u8,
}

___tracy_gpu_zone_begin_callstack_data :: struct {
	srcloc:   u64,
	depth:    i32,
	queryId:  u16,
	_context: u8,
}

___tracy_gpu_zone_end_data :: struct {
	queryId:  u16,
	_context: u8,
}

___tracy_gpu_new_context_data :: struct {
	gpuTime:  i64,
	period:   f32,
	_context: u8,
	flags:    u8,
	type:     u8,
}

___tracy_gpu_context_name_data :: struct {
	_context: u8,
	name:     cstring,
	len:      u16,
}

___tracy_gpu_calibration_data :: struct {
	gpuTime:   i64,
	cpuDelta:  i64,
	_context:  u8,
}

___tracy_gpu_time_sync_data :: struct {
	gpuTime: i64,
	_context: u8,
}

when TRACY_ENABLE {
	when ODIN_OS == .Windows do foreign import tracy "tracy.lib"
	
	when TRACY_MANUAL_LIFETIME {
		@(default_calling_convention="c")
		foreign tracy {
			___tracy_startup_profiler  :: proc() ---
			___tracy_shutdown_profiler :: proc() ---
			___tracy_profiler_started  :: proc() -> i32 ---
		}
	}
	
	@(default_calling_convention="c")
	foreign tracy {
		___tracy_set_thread_name                            :: proc( name: cstring ) ---
		
		___tracy_alloc_srcloc                               :: proc( line: u32, source: cstring, sourceSz: c.size_t, function: cstring, functionSz: c.size_t, color: u32 = 0 ) -> u64 ---
		___tracy_alloc_srcloc_name                          :: proc( line: u32, source: cstring, sourceSz: c.size_t, function: cstring, functionSz: c.size_t, name: cstring, nameSz: c.size_t, color: u32 = 0 ) -> u64 ---

		___tracy_emit_zone_begin                            :: proc( srcloc: ^___tracy_source_location_data, active: b32 ) -> ___tracy_c_zone_context ---
		___tracy_emit_zone_begin_callstack                  :: proc( srcloc: ^___tracy_source_location_data, depth: i32, active: b32 ) -> ___tracy_c_zone_context ---
		___tracy_emit_zone_begin_alloc                      :: proc( srcloc: u64, active: b32 ) -> ___tracy_c_zone_context ---
		___tracy_emit_zone_begin_alloc_callstack            :: proc( srcloc: u64, depth: i32, active: b32 ) -> ___tracy_c_zone_context ---
		___tracy_emit_zone_end                              :: proc( ctx: ___tracy_c_zone_context ) ---
		___tracy_emit_zone_text                             :: proc( ctx: ___tracy_c_zone_context, txt: cstring, size: c.size_t ) ---
		___tracy_emit_zone_text_fmt                         :: proc( ctx: ___tracy_c_zone_context, fmt: cstring, #c_vararg args: ..any ) ---
		___tracy_emit_zone_name                             :: proc( ctx: ___tracy_c_zone_context, txt: cstring, size: c.size_t ) ---
		___tracy_emit_zone_name_fmt                         :: proc( ctx: ___tracy_c_zone_context, fmt: cstring, #c_vararg args: ..any ) ---
		___tracy_emit_zone_color                            :: proc( ctx: ___tracy_c_zone_context, color: u32 ) ---
		___tracy_emit_zone_value                            :: proc( ctx: ___tracy_c_zone_context, value: u64 ) ---
		
		___tracy_emit_gpu_zone_begin                        :: proc( ___tracy_gpu_zone_begin_data ) ---
		___tracy_emit_gpu_zone_begin_callstack              :: proc( ___tracy_gpu_zone_begin_callstack_data ) ---
		___tracy_emit_gpu_zone_begin_alloc                  :: proc( ___tracy_gpu_zone_begin_data ) ---
		___tracy_emit_gpu_zone_begin_alloc_callstack        :: proc( ___tracy_gpu_zone_begin_callstack_data ) ---
		___tracy_emit_gpu_zone_end                          :: proc( ___tracy_gpu_zone_end_data ) ---
		___tracy_emit_gpu_time                              :: proc( ___tracy_gpu_time_data ) ---
		___tracy_emit_gpu_new_context                       :: proc( ___tracy_gpu_new_context_data ) ---
		___tracy_emit_gpu_context_name                      :: proc( ___tracy_gpu_context_name_data ) ---
		___tracy_emit_gpu_calibration                       :: proc( ___tracy_gpu_calibration_data ) ---
		___tracy_emit_gpu_time_sync                         :: proc( ___tracy_gpu_time_sync_data ) ---
		
		___tracy_emit_gpu_zone_begin_serial                 :: proc( ___tracy_gpu_zone_begin_data ) ---
		___tracy_emit_gpu_zone_begin_callstack_serial       :: proc( ___tracy_gpu_zone_begin_callstack_data ) ---
		___tracy_emit_gpu_zone_begin_alloc_serial           :: proc( ___tracy_gpu_zone_begin_data ) ---
		___tracy_emit_gpu_zone_begin_alloc_callstack_serial :: proc( ___tracy_gpu_zone_begin_callstack_data ) ---
		___tracy_emit_gpu_zone_end_serial                   :: proc( ___tracy_gpu_zone_end_data ) ---
		___tracy_emit_gpu_time_serial                       :: proc( ___tracy_gpu_time_data ) ---
		___tracy_emit_gpu_new_context_serial                :: proc( ___tracy_gpu_new_context_data ) ---
		___tracy_emit_gpu_context_name_serial               :: proc( ___tracy_gpu_context_name_data ) ---
		___tracy_emit_gpu_calibration_serial                :: proc( ___tracy_gpu_calibration_data ) ---
		___tracy_emit_gpu_time_sync_serial                  :: proc( ___tracy_gpu_time_sync_data ) ---
		
		
		___tracy_emit_memory_alloc                          :: proc( ptr: rawptr, size: c.size_t ) ---
		___tracy_emit_memory_alloc_callstack                :: proc( ptr: rawptr, size: c.size_t, depth: i32 ) ---
		___tracy_emit_memory_free                           :: proc( ptr: rawptr ) ---
		___tracy_emit_memory_free_callstack                 :: proc( ptr: rawptr, depth: i32 ) ---
		___tracy_emit_memory_alloc_named                    :: proc( ptr: rawptr, size: c.size_t, name: cstring ) ---
		___tracy_emit_memory_alloc_callstack_named          :: proc( ptr: rawptr, size: c.size_t, depth: i32, name: cstring ) ---
		___tracy_emit_memory_free_named                     :: proc( ptr: rawptr, name: cstring ) ---
		___tracy_emit_memory_free_callstack_named           :: proc( ptr: rawptr, depth: i32, name: cstring ) ---
		___tracy_emit_memory_discard                        :: proc( name: cstring ) ---
		___tracy_emit_memory_discard_callstack              :: proc( name: cstring, depth: i32 ) ---
		
		___tracy_emit_logString                             :: proc( severity: TracyMessageSeverity, color: i32, callstack_depth: i32, size: c.size_t, txt: cstring ) ---
		___tracy_emit_logStringL                            :: proc( severity: TracyMessageSeverity, color: i32, callstack_depth: i32, txt: cstring ) ---
		
		___tracy_emit_frame_mark                            :: proc( name: cstring ) ---
		___tracy_emit_frame_mark_start                      :: proc( name: cstring ) ---
		___tracy_emit_frame_mark_end                        :: proc( name: cstring ) ---
		___tracy_emit_frame_image                           :: proc( image: rawptr, w, h: u16, offset: u8, flip: b32 ) ---
		
		___tracy_emit_plot                                  :: proc( name: cstring, val: f64 ) ---
		___tracy_emit_plot_float                            :: proc( name: cstring, val: f32 ) ---
		___tracy_emit_plot_int                              :: proc( name: cstring, val: i64 ) ---
		___tracy_emit_plot_config                           :: proc( name: cstring, type: TracyPlotFormatEnum, step, fill: b32, color: u32 ) ---
		___tracy_emit_message_appinfo                       :: proc( txt: cstring, size: c.size_t ) ---
		
		___tracy_announce_lockable_ctx                      :: proc( srcloc: ^___tracy_source_location_data ) -> ^__tracy_lockable_context_data ---
		___tracy_terminate_lockable_ctx                     :: proc( lockdata: ^__tracy_lockable_context_data ) ---
		___tracy_before_lock_lockable_ctx                   :: proc( lockdata: ^__tracy_lockable_context_data ) -> b32 ---
		___tracy_after_lock_lockable_ctx                    :: proc( lockdata: ^__tracy_lockable_context_data ) ---
		___tracy_after_unlock_lockable_ctx                  :: proc( lockdata: ^__tracy_lockable_context_data ) ---
		___tracy_after_try_lock_lockable_ctx                :: proc( lockdata: ^__tracy_lockable_context_data, acquired: b32 ) ---
		___tracy_mark_lockable_ctx                          :: proc( lockdata: ^__tracy_lockable_context_data, srcloc: ^___tracy_source_location_data ) ---
		___tracy_custom_name_lockable_ctx                   :: proc( lockdata: ^__tracy_lockable_context_data, name: cstring, nameSz: c.size_t ) ---
		
		___tracy_announce_shared_lockable_ctx               :: proc( srcloc: ^___tracy_source_location_data ) -> ^__tracy_shared_lockable_context_data ---
		___tracy_terminate_shared_lockable_ctx              :: proc( lockdata: ^__tracy_shared_lockable_context_data ) ---
		___tracy_before_lock_shared_lockable_ctx            :: proc( lockdata: ^__tracy_shared_lockable_context_data ) -> b32 ---
		___tracy_after_lock_shared_lockable_ctx             :: proc( lockdata: ^__tracy_shared_lockable_context_data ) ---
		___tracy_after_unlock_shared_lockable_ctx           :: proc( lockdata: ^__tracy_shared_lockable_context_data ) ---
		___tracy_after_try_lock_shared_lockable_ctx         :: proc( lockdata: ^__tracy_shared_lockable_context_data, acquired: b32 ) ---
		___tracy_before_lock_shared_shared_lockable_ctx     :: proc( lockdata: ^__tracy_shared_lockable_context_data ) -> b32 ---
		___tracy_after_lock_shared_shared_lockable_ctx      :: proc( lockdata: ^__tracy_shared_lockable_context_data ) ---
		___tracy_after_unlock_shared_shared_lockable_ctx    :: proc( lockdata: ^__tracy_shared_lockable_context_data ) ---
		___tracy_after_try_lock_shared_shared_lockable_ctx  :: proc( lockdata: ^__tracy_shared_lockable_context_data, acquired: b32 ) ---
		___tracy_mark_shared_lockable_ctx                   :: proc( lockdata: ^__tracy_shared_lockable_context_data, srcloc: ^___tracy_source_location_data ) ---
		___tracy_custom_name_shared_lockable_ctx            :: proc( lockdata: ^__tracy_shared_lockable_context_data, name: cstring, nameSz: c.size_t ) ---
		
		___tracy_connected                                  :: proc() -> b32 ---
		
		___tracy_begin_sampling_profiling                   :: proc() -> i32 ---
		___tracy_end_sampling_profiling                     :: proc() ---
		
		___tracy_get_time                                   :: proc() -> i64 ---
	}
	
	when TRACY_FIBERS {
		@(default_calling_convention="c")
		foreign tracy {
			___tracy_fiber_enter                        :: proc( fiber: cstring ) ---
			___tracy_fiber_leave                        :: proc() ---
		}
	}
} else {
	when TRACY_MANUAL_LIFETIME {
		@(default_calling_convention="c")
		foreign tracy {
			___tracy_startup_profiler  :: proc "c" () {}
			___tracy_shutdown_profiler :: proc "c" () {}
			___tracy_profiler_started  :: proc "c" () -> i32 {return {}}
		}
	}

	___tracy_set_thread_name                            :: proc "c" ( name: cstring ) {}
	
	___tracy_alloc_srcloc                               :: proc "c" ( line: u32, source: cstring, sourceSz: c.size_t, function: cstring, functionSz: c.size_t, color: u32 = 0 ) -> u64 {return {}}
	___tracy_alloc_srcloc_name                          :: proc "c" ( line: u32, source: cstring, sourceSz: c.size_t, function: cstring, functionSz: c.size_t, name: cstring, nameSz: c.size_t, color: u32 = 0 ) -> u64 {return {}}

	___tracy_emit_zone_begin                            :: proc "c" ( srcloc: ^___tracy_source_location_data, active: b32 ) -> ___tracy_c_zone_context {return {}}
	___tracy_emit_zone_begin_callstack                  :: proc "c" ( srcloc: ^___tracy_source_location_data, depth: i32, active: b32 ) -> ___tracy_c_zone_context {return {}}
	___tracy_emit_zone_begin_alloc                      :: proc "c" ( srcloc: u64, active: b32 ) -> ___tracy_c_zone_context {return {}}
	___tracy_emit_zone_begin_alloc_callstack            :: proc "c" ( srcloc: u64, depth: i32, active: b32 ) -> ___tracy_c_zone_context {return {}}
	___tracy_emit_zone_end                              :: proc "c" ( ctx: ___tracy_c_zone_context ) {}
	___tracy_emit_zone_text                             :: proc "c" ( ctx: ___tracy_c_zone_context, txt: cstring, size: c.size_t ) {}
	___tracy_emit_zone_text_fmt                         :: proc "c" ( ctx: ___tracy_c_zone_context, fmt: cstring, #c_vararg args: ..any ) {}
	___tracy_emit_zone_name                             :: proc "c" ( ctx: ___tracy_c_zone_context, txt: cstring, size: c.size_t ) {}
	___tracy_emit_zone_name_fmt                         :: proc "c" ( ctx: ___tracy_c_zone_context, fmt: cstring, #c_vararg args: ..any ) {}
	___tracy_emit_zone_color                            :: proc "c" ( ctx: ___tracy_c_zone_context, color: u32 ) {}
	___tracy_emit_zone_value                            :: proc "c" ( ctx: ___tracy_c_zone_context, value: u64 ) {}
	
	___tracy_emit_gpu_zone_begin                        :: proc "c" ( ___tracy_gpu_zone_begin_data ) {}
	___tracy_emit_gpu_zone_begin_callstack              :: proc "c" ( ___tracy_gpu_zone_begin_callstack_data ) {}
	___tracy_emit_gpu_zone_begin_alloc                  :: proc "c" ( ___tracy_gpu_zone_begin_data ) {}
	___tracy_emit_gpu_zone_begin_alloc_callstack        :: proc "c" ( ___tracy_gpu_zone_begin_callstack_data ) {}
	___tracy_emit_gpu_zone_end                          :: proc "c" ( ___tracy_gpu_zone_end_data ) {}
	___tracy_emit_gpu_time                              :: proc "c" ( ___tracy_gpu_time_data ) {}
	___tracy_emit_gpu_new_context                       :: proc "c" ( ___tracy_gpu_new_context_data ) {}
	___tracy_emit_gpu_context_name                      :: proc "c" ( ___tracy_gpu_context_name_data ) {}
	___tracy_emit_gpu_calibration                       :: proc "c" ( ___tracy_gpu_calibration_data ) {}
	___tracy_emit_gpu_time_sync                         :: proc "c" ( ___tracy_gpu_time_sync_data ) {}
	
	___tracy_emit_gpu_zone_begin_serial                 :: proc "c" ( ___tracy_gpu_zone_begin_data ) {}
	___tracy_emit_gpu_zone_begin_callstack_serial       :: proc "c" ( ___tracy_gpu_zone_begin_callstack_data ) {}
	___tracy_emit_gpu_zone_begin_alloc_serial           :: proc "c" ( ___tracy_gpu_zone_begin_data ) {}
	___tracy_emit_gpu_zone_begin_alloc_callstack_serial :: proc "c" ( ___tracy_gpu_zone_begin_callstack_data ) {}
	___tracy_emit_gpu_zone_end_serial                   :: proc "c" ( ___tracy_gpu_zone_end_data ) {}
	___tracy_emit_gpu_time_serial                       :: proc "c" ( ___tracy_gpu_time_data ) {}
	___tracy_emit_gpu_new_context_serial                :: proc "c" ( ___tracy_gpu_new_context_data ) {}
	___tracy_emit_gpu_context_name_serial               :: proc "c" ( ___tracy_gpu_context_name_data ) {}
	___tracy_emit_gpu_calibration_serial                :: proc "c" ( ___tracy_gpu_calibration_data ) {}
	___tracy_emit_gpu_time_sync_serial                  :: proc "c" ( ___tracy_gpu_time_sync_data ) {}
	
	
	___tracy_emit_memory_alloc                          :: proc "c" ( ptr: rawptr, size: c.size_t ) {}
	___tracy_emit_memory_alloc_callstack                :: proc "c" ( ptr: rawptr, size: c.size_t, depth: i32 ) {}
	___tracy_emit_memory_free                           :: proc "c" ( ptr: rawptr ) {}
	___tracy_emit_memory_free_callstack                 :: proc "c" ( ptr: rawptr, depth: i32 ) {}
	___tracy_emit_memory_alloc_named                    :: proc "c" ( ptr: rawptr, size: c.size_t, name: cstring ) {}
	___tracy_emit_memory_alloc_callstack_named          :: proc "c" ( ptr: rawptr, size: c.size_t, depth: i32, name: cstring ) {}
	___tracy_emit_memory_free_named                     :: proc "c" ( ptr: rawptr, name: cstring ) {}
	___tracy_emit_memory_free_callstack_named           :: proc "c" ( ptr: rawptr, depth: i32, name: cstring ) {}
	___tracy_emit_memory_discard                        :: proc "c" ( name: cstring ) {}
	___tracy_emit_memory_discard_callstack              :: proc "c" ( name: cstring, depth: i32 ) {}
	
	___tracy_emit_logString                             :: proc "c" ( severity: TracyMessageSeverity, color: i32, callstack_depth: i32, size: c.size_t, txt: cstring ) {}
	___tracy_emit_logStringL                            :: proc "c" ( severity: TracyMessageSeverity, color: i32, callstack_depth: i32, txt: cstring ) {}
	
	___tracy_emit_frame_mark                            :: proc "c" ( name: cstring ) {}
	___tracy_emit_frame_mark_start                      :: proc "c" ( name: cstring ) {}
	___tracy_emit_frame_mark_end                        :: proc "c" ( name: cstring ) {}
	___tracy_emit_frame_image                           :: proc "c" ( image: rawptr, w, h: u16, offset: u8, flip: b32 ) {}
	
	___tracy_emit_plot                                  :: proc "c" ( name: cstring, val: f64 ) {}
	___tracy_emit_plot_float                            :: proc "c" ( name: cstring, val: f32 ) {}
	___tracy_emit_plot_int                              :: proc "c" ( name: cstring, val: i64 ) {}
	___tracy_emit_plot_config                           :: proc "c" ( name: cstring, type: TracyPlotFormatEnum, step, fill: b32, color: u32 ) {}
	___tracy_emit_message_appinfo                       :: proc "c" ( txt: cstring, size: c.size_t ) {}
	
	___tracy_announce_lockable_ctx                      :: proc "c" ( srcloc: ^___tracy_source_location_data ) -> ^__tracy_lockable_context_data {return {}}
	___tracy_terminate_lockable_ctx                     :: proc "c" ( lockdata: ^__tracy_lockable_context_data ) {}
	___tracy_before_lock_lockable_ctx                   :: proc "c" ( lockdata: ^__tracy_lockable_context_data ) -> b32 {return {}}
	___tracy_after_lock_lockable_ctx                    :: proc "c" ( lockdata: ^__tracy_lockable_context_data ) {}
	___tracy_after_unlock_lockable_ctx                  :: proc "c" ( lockdata: ^__tracy_lockable_context_data ) {}
	___tracy_after_try_lock_lockable_ctx                :: proc "c" ( lockdata: ^__tracy_lockable_context_data, acquired: b32 ) {}
	___tracy_mark_lockable_ctx                          :: proc "c" ( lockdata: ^__tracy_lockable_context_data, srcloc: ^___tracy_source_location_data ) {}
	___tracy_custom_name_lockable_ctx                   :: proc "c" ( lockdata: ^__tracy_lockable_context_data, name: cstring, nameSz: c.size_t ) {}
	
	___tracy_announce_shared_lockable_ctx               :: proc "c" ( srcloc: ^___tracy_source_location_data ) -> ^__tracy_shared_lockable_context_data {return {}}
	___tracy_terminate_shared_lockable_ctx              :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data ) {}
	___tracy_before_lock_shared_lockable_ctx            :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data ) -> b32 {return {}}
	___tracy_after_lock_shared_lockable_ctx             :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data ) {}
	___tracy_after_unlock_shared_lockable_ctx           :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data ) {}
	___tracy_after_try_lock_shared_lockable_ctx         :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data, acquired: b32 ) {}
	___tracy_before_lock_shared_shared_lockable_ctx     :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data ) -> b32 {return {}}
	___tracy_after_lock_shared_shared_lockable_ctx      :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data ) {}
	___tracy_after_unlock_shared_shared_lockable_ctx    :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data ) {}
	___tracy_after_try_lock_shared_shared_lockable_ctx  :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data, acquired: b32 ) {}
	___tracy_mark_shared_lockable_ctx                   :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data, srcloc: ^___tracy_source_location_data ) {}
	___tracy_custom_name_shared_lockable_ctx            :: proc "c" ( lockdata: ^__tracy_shared_lockable_context_data, name: cstring, nameSz: c.size_t ) {}
	
	___tracy_connected                                  :: proc "c" () -> b32 {return {}}
	
	___tracy_begin_sampling_profiling                   :: proc "c" () -> i32 {return {}}
	___tracy_end_sampling_profiling                     :: proc "c" () {}
	
	___tracy_get_time                                   :: proc "c" () -> i64 {return {}}
	
	when TRACY_FIBERS {
		@(default_calling_convention="c")
		___tracy_fiber_enter                        :: proc "c" ( fiber: cstring ) {}
		___tracy_fiber_leave                        :: proc "c" () {}
	}
}