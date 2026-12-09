class_name GameSettings
extends RefCounted
## 사용자 환경 설정 (언어, 마우스 감도, 화면 모드/해상도, 밝기, 마스터 볼륨). 세이브 데이터와 분리된 user://settings.cfg 에 저장.
## 정적 클래스: 어디서든 GameSettings.load_settings() / apply() 로 사용.

const MODE_WINDOWED := 0
const MODE_FULLSCREEN := 1
const MODE_KEYS := ["UI_SETTINGS_MODE_WINDOWED", "UI_SETTINGS_MODE_FULLSCREEN"]  # 화면 모드 표시 이름 (번역 키)

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]
## 기본값: 개발/테스트용으로 2560×1440 창 모드 (project.godot 의 window_*_override 와 일치시킬 것)
const DEFAULT_WINDOW_MODE := MODE_WINDOWED
const DEFAULT_RESOLUTION := Vector2i(2560, 1440)
## 마우스 감도 배율 (Player.MOUSE_SENS 에 곱한다)
const SENSITIVITY_MIN := 0.1
const SENSITIVITY_MAX := 3.0
const SENSITIVITY_STEP := 0.05
const DEFAULT_SENSITIVITY := 1.0
## 화면 밝기 배율 (3D 화면의 Environment.adjustment_brightness, LightingRig 가 적용)
const BRIGHTNESS_MIN := 0.5
const BRIGHTNESS_MAX := 1.5
const BRIGHTNESS_STEP := 0.05
const DEFAULT_BRIGHTNESS := 1.0
## 마스터 볼륨 (0~1, Master 버스)
const VOLUME_STEP := 0.05
const DEFAULT_MASTER_VOLUME := 1.0
## 지원 언어 (localization/*.csv 의 열). OS 언어를 따르지 않고 설정값을 쓴다.
const LOCALES := ["ko", "en"]
## 언어 선택 목록에 보이는 이름. 번역하지 않고 각 언어로 적는다.
const LOCALE_NAMES := {"ko": "한국어", "en": "English"}
const DEFAULT_LOCALE := "ko"

static var path := "user://settings.cfg"  # 테스트에서 교체 가능
static var window_mode := DEFAULT_WINDOW_MODE
static var resolution := DEFAULT_RESOLUTION
static var mouse_sensitivity := DEFAULT_SENSITIVITY
static var locale := DEFAULT_LOCALE
static var brightness := DEFAULT_BRIGHTNESS
static var master_volume := DEFAULT_MASTER_VOLUME


## 창 모드로 현재 모니터의 사용 가능 영역(작업 표시줄 제외)에 들어가는 해상도 목록.
## 화면 크기를 알 수 없으면(헤드리스) 전체 목록.
static func available_resolutions() -> Array[Vector2i]:
	var screen := DisplayServer.screen_get_usable_rect().size
	if screen.x <= 0 or screen.y <= 0:
		return RESOLUTIONS.duplicate()
	var out: Array[Vector2i] = []
	for r in RESOLUTIONS:
		if r.x <= screen.x and r.y <= screen.y:
			out.append(r)
	if out.is_empty():
		out.append(RESOLUTIONS[0])
	return out


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	window_mode = clampi(int(cfg.get_value("display", "window_mode", DEFAULT_WINDOW_MODE)), MODE_WINDOWED, MODE_FULLSCREEN)
	var r: Variant = cfg.get_value("display", "resolution", DEFAULT_RESOLUTION)
	resolution = r if r is Vector2i else DEFAULT_RESOLUTION
	set_mouse_sensitivity(float(cfg.get_value("input", "mouse_sensitivity", DEFAULT_SENSITIVITY)))
	set_locale(str(cfg.get_value("general", "locale", DEFAULT_LOCALE)))
	set_brightness(float(cfg.get_value("display", "brightness", DEFAULT_BRIGHTNESS)))
	set_master_volume(float(cfg.get_value("audio", "master_volume", DEFAULT_MASTER_VOLUME)))


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "window_mode", window_mode)
	cfg.set_value("display", "resolution", resolution)
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("general", "locale", locale)
	cfg.set_value("display", "brightness", brightness)
	cfg.set_value("audio", "master_volume", master_volume)
	var err := cfg.save(path)
	if err != OK:
		push_error("settings save failed: %s" % error_string(err))


static func reset_to_defaults() -> void:
	window_mode = DEFAULT_WINDOW_MODE
	resolution = DEFAULT_RESOLUTION
	mouse_sensitivity = DEFAULT_SENSITIVITY
	locale = DEFAULT_LOCALE
	brightness = DEFAULT_BRIGHTNESS
	master_volume = DEFAULT_MASTER_VOLUME


## 언어 설정 (지원하지 않는 값이면 기본 언어). 적용은 apply_locale.
static func set_locale(value: String) -> void:
	locale = value if LOCALES.has(value) else DEFAULT_LOCALE


## 현재 언어 설정을 번역 서버에 적용한다. 창 조작과 달리 헤드리스·내장 실행에서도 적용된다.
static func apply_locale() -> void:
	TranslationServer.set_locale(locale)


## 밝기 배율 설정 (허용 범위로 제한). 화면 반영은 LightingRig (EventBus.settings_applied).
static func set_brightness(value: float) -> void:
	brightness = clampf(value, BRIGHTNESS_MIN, BRIGHTNESS_MAX)


## 마스터 볼륨 설정 (0~1). 적용은 apply_audio.
static func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)


## 마스터 볼륨을 Master 버스에 적용한다 (0 이면 음소거). 헤드리스에서도 적용된다.
static func apply_audio() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus, master_volume <= 0.0)
	if master_volume > 0.0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(master_volume))


## 감도 배율 설정 (허용 범위로 제한).
static func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = clampf(value, SENSITIVITY_MIN, SENSITIVITY_MAX)


## 창 모드/크기 변경이 가능한 실행 환경인지.
## 에디터 Game 탭 내장 실행(embedded)에서는 OS 창을 이동·리사이즈·전체화면 할 수 없고,
## 헤드리스에는 창이 없다.
static func can_change_window() -> bool:
	return DisplayServer.get_name() != "headless" and not Engine.is_embedded_in_editor()


## 현재 설정을 창에 적용. 전체 화면은 모니터 해상도를 사용하므로 resolution 은 창 모드에만 적용.
## 변경 불가 환경에서는 아무것도 하지 않는다 (설정값은 저장되어 단독 실행 시 적용).
static func apply(window: Window) -> void:
	if not can_change_window():
		return
	if window_mode == MODE_FULLSCREEN:
		window.mode = Window.MODE_FULLSCREEN
		return
	window.mode = Window.MODE_WINDOWED
	var size := fitted_resolution()
	window.size = size
	var screen_id := window.current_screen
	var origin := DisplayServer.screen_get_position(screen_id)
	var screen := DisplayServer.screen_get_size(screen_id)
	window.position = origin + (screen - size) / 2


## 설정 해상도가 현재 모니터에 들어가지 않으면 들어가는 것 중 가장 큰 해상도로 대체.
static func fitted_resolution() -> Vector2i:
	var available := available_resolutions()
	return resolution if available.has(resolution) else available[-1]
