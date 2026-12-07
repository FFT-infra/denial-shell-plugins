/**
 * Denial Shell QuickJS-ng Script SDK v1 — TypeScript Ambient Declarations
 *
 * Reference this file in your pack's `jsconfig.json` / `tsconfig.json` or via:
 *   /// <reference path="../../docs/script-sdk/denial-shell.d.ts" />
 *
 * Matches the live QuickJS-ng runtime preludes (`script_sdk_prelude.dart`,
 * `script_sdk_ui_prelude.dart`, `script_sdk_host_prelude.dart`),
 * `ScriptPermissionsStore`, `ShellDataBus`, `ShellActionDispatcher`, and
 * `ShellManifest` v1 (`schemaVersion: 1`).
 */

// ---------------------------------------------------------------------------
// 1. Pack Manifest (`package.json`) & Permissions
// ---------------------------------------------------------------------------

type ScriptPackMode = 'shell' | 'widget' | 'service';

/**
 * Canonical host capability permissions recognized by `ScriptPermissionsStore`
 * and togglable live inside Settings -> Extensions & Studio (`shell.extensions#packs`).
 *
 * Note: `network.localhost` is required in addition to `network.http` to reach
 * loopback services (`localhost`, `127.0.0.0/8`, `::1`).
 *
 * Action permissions may also include canonical action IDs or domain wildcards
 * such as `audio.*`, `display.*`, `network.*`, `bluetooth.*`, `power.*`,
 * `notifications.*`, `clipboard.*`, `vpn.*`, `keyboard.*`, `tray.*`, `dialog.*`,
 * `capture.*`, `wallpaper.*`, `window.*`, `panel.*`, or `calendar.refresh`.
 */
type ScriptHostPermission =
  | 'network.http'
  | 'network.localhost'
  | 'system.exec'
  | 'system.dbus'
  | 'system.notify'
  | 'fs.read'
  | 'fs.write'
  | 'clipboard.read'
  | 'clipboard.write';

type ScriptPermission = ScriptHostPermission | (string & {});

interface ScriptActionContribution {
  /** Short verb (`toggle`) or full namespaced ID (`script.<packId>.<verb>`). */
  id: string;
  title?: string;
  shortcut?: string;
}

interface ScriptLauncherContribution {
  enabled?: boolean;
  /** Optional trigger prefix (for example `=` for a calculator). */
  prefix?: string;
}

interface ScriptPackContributions {
  modes?: Array<'shell' | 'widget' | 'overlay' | 'panel' | 'dashtab' | 'service' | string>;
  service?: boolean;
  launcherSource?: boolean | ScriptLauncherContribution;
  panels?: string[];
  dashTabs?: string[];
  actions?: Array<string | ScriptActionContribution>;
  shortcuts?: Array<string | ScriptActionContribution>;
}

interface DenialScriptPackageJson {
  /** Pack identifier matching `^[a-z0-9_-]{1,64}$`. Defaults to folder name. */
  id?: string;
  name: string;
  zhName?: string;
  version?: string;
  description?: string;
  mode: ScriptPackMode;
  /** Relative CommonJS entry script inside the pack directory. Default: `index.js`. */
  main?: string;
  enabled?: boolean;
  /** For `mode: "shell"`, marks this pack as the persisted active desktop shell. */
  active?: boolean;
  /** Built-in manifest ID used for automatic fault fallback. Default: `"mac"`. */
  fallbackManifestId?: string;
  permissions?: ScriptPermission[];
  /** QuickJS heap cap in MiB (clamped 2..128, default 16). */
  memoryLimitMb?: number;
  memoryLimitBytes?: number;
  /** Per-turn JS execution deadline in ms (clamped 25..5000, default 250). */
  timeoutMs?: number;
  contributes?: ScriptPackContributions;
}

// ---------------------------------------------------------------------------
// 2. ShellDataBus Topics & Snapshot Shapes
// ---------------------------------------------------------------------------

interface ShellBusTimeSnapshot {
  hhmm: string;
  hhmmss: string;
  hour: number;
  minute: number;
  second: number;
  weekday: string;
  day: string;
  month: number;
  year: number;
  monthYear: string;
  iso: string;
}

interface ShellBusMediaPlayerItem {
  available: boolean;
  playing: boolean;
  status: string;
  serviceName: string;
  identity: string;
  desktopEntry: string;
  title: string;
  artist: string;
  album: string;
  artUrl: string;
  positionMs: number;
  lengthMs: number;
  progress: number;
  canNext: boolean;
  canPrev: boolean;
  canSeek: boolean;
  canRaise: boolean;
}

interface ShellBusMediaSnapshot extends ShellBusMediaPlayerItem {
  artAccentHex?: string;
  elapsedLabel: string;
  remainingLabel: string;
  players: ShellBusMediaPlayerItem[];
  /** Populated when subscribed to `media.spectrum` and audio is playing. */
  spectrum?: number[];
}

interface ShellBusLyricLine {
  timeMs: number;
  text: string;
}

interface ShellBusLyricsSnapshot {
  available: boolean;
  source: 'none' | 'mpris' | 'localLrc' | 'lrclib';
  current: string;
  prev: string;
  next: string;
  lineIndex: number;
  lines: ShellBusLyricLine[];
}

interface ShellBusWeatherHourlyPoint {
  timeMs: number;
  tempC: number;
  tempRawC: number;
  wmoCode: number;
  precipProb: number;
  condition: string;
  iconName: string;
}

interface ShellBusWeatherDailyPoint {
  date: string;
  highC: number;
  lowC: number;
  tempMaxC: number;
  tempMinC: number;
  wmoCode: number;
  uvMax: number;
  sunriseMs: number;
  sunsetMs: number;
  condition: string;
  iconName: string;
}

interface ShellBusWeatherSnapshot {
  available: boolean;
  city: string;
  tempC: number;
  feelsLikeC: number;
  tempRawC: number;
  feelsLikeRawC: number;
  tempF: number;
  highC: number;
  lowC: number;
  humidity: number;
  windKmh: number;
  wmoCode: number;
  uvIndex: number;
  sunriseMs: number;
  sunsetMs: number;
  condition: string;
  iconName: string;
  fetchedAtMs: number;
  hourly: ShellBusWeatherHourlyPoint[];
  daily: ShellBusWeatherDailyPoint[];
  error?: string | null;
}

interface ShellBusTelemetrySnapshot {
  cpu: {
    percent: number;
    history: number[];
    tempC?: number | null;
    tempSource: string;
  };
  gpus: Array<{
    id: string;
    label: string;
    percent: number;
    history: number[];
    tempC?: number | null;
  }>;
  memory: {
    ramPercent: number;
    ramUsedGiB: number;
    ramTotalGiB: number;
    swapPercent: number;
    hasSwap: boolean;
  };
  network: {
    rxBytesPerSec: number;
    txBytesPerSec: number;
    rxLabel: string;
    txLabel: string;
    rxHistory: number[];
    txHistory: number[];
    primaryInterface: string;
  };
  disks: Array<{
    mountPoint: string;
    filesystem: string;
    usedPercent: number;
    usedBytes: number;
    totalBytes: number;
  }>;
  rootDisk: {
    usedPercent: number;
  };
  topProcesses?: Array<{
    pid: number;
    name: string;
    cpuPercent: number;
    memPercent: number;
  }>;
}

/** Legacy compatibility alias injected alongside `telemetry`. */
interface ShellBusSystemAliasSnapshot {
  cpu: number;
  ram: number;
  temp: number;
  netRx: string;
  cpuHistory: number[];
}

interface ShellBusNetworkSnapshot {
  wifi: {
    available: boolean;
    enabled: boolean;
    scanning: boolean;
    connected: boolean;
    ssid: string;
    strength: number;
    isHotspot: boolean;
    networks: Array<{
      ssid: string;
      strength: number;
      secured: boolean;
      connected: boolean;
      saved: boolean;
      hotspot: boolean;
      busy: boolean;
    }>;
  };
  ethernet: {
    connected: boolean;
  };
}

interface ShellBusBluetoothSnapshot {
  available: boolean;
  powered: boolean;
  discovering: boolean;
  summary: string;
  connectedCount: number;
  devices: Array<{
    address: string;
    name: string;
    icon: string;
    connected: boolean;
    paired: boolean;
    batteryPercent?: number | null;
    busy: boolean;
  }>;
}

interface ShellBusAudioSnapshot {
  available: boolean;
  volume: number;
  muted: boolean;
  activeOutput: {
    id: number;
    name: string;
    description: string;
    iconKind: 'speaker' | 'headphones' | 'bluetooth' | 'hdmi';
  } | null;
  outputs: Array<{
    id: number;
    name: string;
    description: string;
    active: boolean;
    available: boolean;
    iconKind: 'speaker' | 'headphones' | 'bluetooth' | 'hdmi';
  }>;
  apps: Array<{
    id: number;
    name: string;
    appId: string;
    volume: number;
    muted: boolean;
    outputName: string;
  }>;
  mic: {
    available: boolean;
    volume: number;
    muted: boolean;
    activeInput: { id: number; name: string; description: string } | null;
    inputs: Array<{
      id: number;
      name: string;
      description: string;
      active: boolean;
      available: boolean;
    }>;
  };
}

interface ShellBusBatterySnapshot {
  present: boolean;
  percent: number;
  charging: boolean;
  held: boolean;
  onAc: boolean;
  status: 'Held' | 'Charging' | 'Full' | 'Discharging';
  powerWatts?: number | null;
  healthPercent?: number | null;
  timeRemainingSec?: number | null;
}

interface ShellBusPowerSnapshot {
  systemAvailable: boolean;
  gpuAvailable: boolean;
  pboAvailable: boolean;
  profile: string;
  gpuPreset: string;
  pboProfile: string;
  caffeineActive: boolean;
  caffeineRemainingSec?: number | null;
}

interface ShellBusNightLightSnapshot {
  enabled: boolean;
  kelvin: number;
  gamma: number;
  contrast: number;
  schedule: Record<string, unknown>;
}

interface ShellBusDisplaySnapshot {
  brightness: number;
  brightnessAvailable: boolean;
  nightLight: boolean;
  nightLightKelvin: number;
  nightLightGamma: number;
  nightLightContrast: number;
  nightLightSchedule: Record<string, unknown>;
  darkMode: boolean;
  output: {
    name: string;
    monitorId: number;
    width?: number;
    height?: number;
    scale?: number;
  };
  outputs?: Array<{
    name: string;
    monitorId: number;
    width: number;
    height: number;
    scale: number;
  }>;
}

interface ShellBusWorkspacesSnapshot {
  enabled: boolean;
  active: number;
  count: number;
  occupied: number[];
  items: Array<{
    id: number;
    name: string;
    active: boolean;
    occupied: boolean;
    windowCount: number;
    windowIds: number[];
    appIds: string[];
    urgent: boolean;
  }>;
}

interface ShellBusWindowsSnapshot {
  count: number;
  desktopVisible: boolean;
  focused: {
    id: number | null;
    appId: string;
    appName: string;
    title: string;
    workspaceId: number;
    minimized: boolean;
    tiled: boolean;
  };
  items: Array<{
    id: number;
    appId: string;
    appName: string;
    title: string;
    workspaceId: number;
    active: boolean;
    minimized: boolean;
    tiled: boolean;
    wantsAttention: boolean;
  }>;
}

interface ShellBusClipboardSnapshot {
  available: boolean;
  loading: boolean;
  paused: boolean;
  locked: boolean;
  revision: number;
  activeId?: number | null;
  count: number;
  items: Array<{
    id: number;
    preview: string;
    mimeType: string;
    kind: string;
    isImage: boolean;
    thumbnailPath?: string;
    imagePath?: string;
    width: number;
    height: number;
    byteLength: number;
    pinned: boolean;
    active: boolean;
    sourceAppId: string;
    sourceTitle: string;
    capturedAtMs: number;
  }>;
}

interface ShellBusNotificationEntry {
  id: number;
  appName: string;
  appIcon: string;
  desktopEntry: string;
  summary: string;
  body: string;
  urgency: string;
  category: string;
  timeMs: number;
  unread: boolean;
  clearable: boolean;
  resident: boolean;
  hasProgress: boolean;
  progress: number;
  opensApp: boolean;
  actions: Array<{ key: string; label: string }>;
  messages: Array<{ sender: string; text: string }>;
}

interface ShellBusNotificationsSnapshot {
  unread: number;
  dnd: boolean;
  totalCount: number;
  banners: ShellBusNotificationEntry[];
  groups: Array<{
    key: string;
    appName: string;
    count: number;
    stacked: boolean;
    unread: boolean;
    clearable: boolean;
    summary: ShellBusNotificationEntry | null;
    members: ShellBusNotificationEntry[];
  }>;
}

interface ShellBusWallpaperSnapshot {
  currentPath: string;
  kind: string;
  persistenceValue: string;
  darkness: number;
  zoom: number;
  alignmentX: number;
  alignmentY: number;
  selectorVisible: boolean;
  loading: boolean;
  candidateCount: number;
  candidates: Array<{
    key: string;
    id: string;
    providerId: string;
    label: string;
    previewUri: string;
    width: number;
    height: number;
    persistenceValue: string;
  }>;
}

interface ShellBusVpnSnapshot {
  connected: boolean;
  activeName: string;
  activeKind: string;
  connections: Array<{
    name: string;
    kind: 'nm-vpn' | 'tailscale' | 'wireguard' | string;
    active: boolean;
    detail?: string;
    managedByNm?: boolean;
  }>;
}

interface ShellBusKeyboardSnapshot {
  layout: string;
  variant: string;
  layoutLabel: string;
  activeIndex: number;
  layouts: Array<{ layout: string; variant: string; label: string }>;
  fcitxAvailable: boolean;
  ibusAvailable: boolean;
  imeAvailable: boolean;
  imeBackend: string;
  imActive: boolean;
  imName: string;
  capsLock: boolean;
  numLock: boolean;
}

interface ShellBusCalendarEvent {
  title: string;
  startMs: number;
  endMs: number;
  allDay: boolean;
  location: string;
  inMinutes: number;
  dateKey: string;
  timeLabel: string;
}

interface ShellBusCalendarSnapshot {
  available: boolean;
  fileCount: number;
  events: ShellBusCalendarEvent[];
  todayEvents: ShellBusCalendarEvent[];
  todayCount: number;
  nextEvent: ShellBusCalendarEvent | null;
  eventDates: string[];
  updatedAtMs: number;
}

interface ShellBusPaletteSnapshot {
  dark: boolean;
  sourceKey: string;
  seedHex: string;
  hue: number;
  chroma: number;
  hct: Record<string, string>;
  strip?: Record<string, { luma: number; darkInk: boolean }>;
}

interface ShellBusTraySnapshot {
  visible: boolean;
  count: number;
  attentionCount: number;
  items: Array<{
    id: string;
    key: string;
    title: string;
    source: string;
    status: string;
    iconName: string;
    menuAvailable: boolean;
    primaryOpensMenu: boolean;
    tier: string;
  }>;
}

interface ShellBusPrivacySnapshot {
  micActive: boolean;
  cameraActive: boolean;
  screenCaptureActive: boolean;
  micUsers: Array<{ pid: number; appId: string; name: string }>;
  cameraUsers: Array<{ pid: number; appId: string; name: string }>;
  screenCaptureUsers: Array<{ pid: number; appId: string; name: string }>;
}

interface ShellBusSnapshot {
  time?: ShellBusTimeSnapshot;
  media?: ShellBusMediaSnapshot;
  lyrics?: ShellBusLyricsSnapshot;
  weather?: ShellBusWeatherSnapshot;
  telemetry?: ShellBusTelemetrySnapshot;
  system?: ShellBusSystemAliasSnapshot;
  network?: ShellBusNetworkSnapshot;
  wifi?: { ssid: string; connected: boolean; strength: number };
  bluetooth?: ShellBusBluetoothSnapshot;
  audio?: ShellBusAudioSnapshot;
  battery?: ShellBusBatterySnapshot;
  power?: ShellBusPowerSnapshot;
  display?: ShellBusDisplaySnapshot;
  nightLight?: ShellBusNightLightSnapshot;
  workspaces?: ShellBusWorkspacesSnapshot;
  windows?: ShellBusWindowsSnapshot;
  clipboard?: ShellBusClipboardSnapshot;
  notifications?: ShellBusNotificationsSnapshot;
  wallpaper?: ShellBusWallpaperSnapshot;
  vpn?: ShellBusVpnSnapshot;
  keyboard?: ShellBusKeyboardSnapshot;
  calendar?: ShellBusCalendarSnapshot;
  palette?: ShellBusPaletteSnapshot;
  tray?: ShellBusTraySnapshot;
  privacy?: ShellBusPrivacySnapshot;
  updates?: Record<string, unknown>;
  timer?: {
    active: boolean;
    paused: boolean;
    remainingSec: number;
    totalSec: number;
    progress: number;
    label: string;
  };
  progress?: {
    active: boolean;
    count: number;
    percent: number;
    urgent: boolean;
    items: Array<{ appId: string; count: number; progress: number; urgent: boolean }>;
  };
  recording?: {
    active: boolean;
    available: boolean;
    busy: boolean;
    elapsedSec: number;
    label: string;
    target: string;
  };
  shell?: Record<string, unknown>;
  script?: Record<string, Record<string, unknown>>;
  outputs?: Record<string, Record<string, unknown>>;
}

type ShellBusTopicName =
  | 'time'
  | 'time.second'
  | 'time.hhmmss'
  | 'time.second_tick'
  | 'media'
  | 'media.spectrum'
  | 'lyrics'
  | 'weather'
  | 'telemetry'
  | 'system'
  | 'network'
  | 'wifi'
  | 'bluetooth'
  | 'audio'
  | 'battery'
  | 'power'
  | 'display'
  | 'nightLight'
  | 'night_light'
  | 'workspaces'
  | 'windows'
  | 'clipboard'
  | 'notifications'
  | 'wallpaper'
  | 'vpn'
  | 'keyboard'
  | 'calendar'
  | 'palette'
  | 'tray'
  | 'privacy'
  | 'updates'
  | 'timer'
  | 'progress'
  | 'recording'
  | 'shell'
  | 'script'
  | `script.${string}`;

// ---------------------------------------------------------------------------
// 3. Actions, Settings, State, Storage & Pack Metadata
// ---------------------------------------------------------------------------

interface ShellActionTarget {
  surfaceId?: string;
  outputName?: string;
  monitorId?: number;
}

interface ShellActionEnvelope {
  id: string;
  params?: Record<string, unknown>;
  target?: ShellActionTarget;
}

type UiActionRef =
  | string
  | ShellActionEnvelope
  | ((params: Record<string, unknown>) => void);

interface ShellActionDispatchResult {
  ok: boolean;
  status?: 'ok' | 'unhandled' | 'denied' | 'error';
  message?: string;
  error?: string;
  data?: Record<string, unknown>;
}

interface DenialBusApi {
  /** Subscribes this pack to one or more Zero-Idle `ShellDataBus` topics. */
  subscribe(topics: ShellBusTopicName | ShellBusTopicName[]): void;
  /** Reads a dotted path from the current bus snapshot (e.g. `media.title`). */
  get<T = unknown>(dottedPath: string, fallback?: T): T;
  /**
   * Publishes a JSON value under `script.<packId>.<keyOrTopic>` (or full
   * `script.<packId>.*` path). Built-in system topics are write-protected.
   */
  publish(keyOrTopic: string, value: unknown): boolean;
}

interface DenialActionsApi {
  envelope(
    id: string,
    params?: Record<string, unknown>,
    target?: ShellActionTarget,
  ): ShellActionEnvelope;
  /** Dispatches a permission-checked canonical action envelope asynchronously. */
  dispatch(
    action: UiActionRef,
    params?: Record<string, unknown>,
    target?: ShellActionTarget,
  ): Promise<ShellActionDispatchResult>;
  /**
   * Registers a custom pack action handler (`script.<packId>.<verb>`).
   * Returns the full canonical action ID.
   */
  register(
    verbOrFullId: string,
    handler: (params: Record<string, unknown>) => void,
  ): string;
}

type SettingOptionKind =
  | 'toggle'
  | 'intRange'
  | 'doubleRange'
  | 'choice'
  | 'multiChoice'
  | 'text'
  | 'color'
  | 'icon'
  | 'stringList'
  | 'secret';

interface SettingOptionChoice {
  value: string;
  label: string;
}

interface SettingSchemaOption {
  key: string;
  label: string;
  kind: SettingOptionKind;
  defaultValue?: unknown;
  description?: string;
  min?: number;
  max?: number;
  step?: number;
  unit?: string;
  choices?: SettingOptionChoice[];
  placeholder?: string;
  maxLength?: number;
  visibleWhen?: string;
}

interface SettingsVisibleWhenRule {
  key: string;
  op?: 'eq' | 'neq' | 'truthy' | 'falsy';
  value?: unknown;
}

interface SettingsHubOverrideSpec {
  title?: string;
  zhTitle?: string;
  subtitle?: string;
  zhSubtitle?: string;
  hiddenTabs?: string[];
  hiddenSections?: string[];
  preferredTab?: string;
  order?: number;
  hidden?: boolean;
}

interface SettingsSectionSpec {
  id: string;
  hubId?: string;
  tabId?: string;
  title: string;
  zhTitle?: string;
  description?: string;
  zhDescription?: string;
  optionKeys?: string[];
  visibleWhen?: string | SettingsVisibleWhenRule;
}

interface SettingsPageSpec {
  id: string;
  title: string;
  zhTitle?: string;
  subtitle?: string;
  zhSubtitle?: string;
  icon?: string;
  order?: number;
  sections?: SettingsSectionSpec[];
}

interface SettingsBlueprintSpec {
  hubOverrides?: Record<string, SettingsHubOverrideSpec>;
  customPages?: SettingsPageSpec[];
  customSections?: SettingsSectionSpec[];
  hubOrder?: string[];
}

interface DenialSettingsApi {
  /** Declares Settings UI schema rendered automatically by `ManifestSettingsForm`. */
  define(schema: SettingSchemaOption[]): void;
  /** Declares preset-adaptive Settings hub overrides, custom pages, and conditional sections. */
  defineLayout(blueprint: SettingsBlueprintSpec | null): void;
  get<T = unknown>(key: string, fallback?: T): T;
}

interface DenialStateApi {
  /** Reads volatile hot-reload-preserved pack state. */
  get<T = unknown>(key: string, fallback?: T): T;
  /** Mutates volatile pack state and triggers a reactive re-render. */
  set(key: string, value: unknown): void;
  all(): Record<string, unknown>;
}

interface DenialStorageApi {
  /** Reads persisted JSON data stored under `<root>/script_data/<packId>/storage.json`. */
  get<T = unknown>(key: string, fallback?: T): T;
  /** Writes persisted JSON data atomically and triggers a reactive re-render. */
  set(key: string, value: unknown): boolean;
  delete(key: string): boolean;
  keys(): string[];
}

interface DenialPackMeta {
  readonly id: string;
  readonly name: string;
  readonly mode: ScriptPackMode;
  readonly dir: string;
  readonly fallbackManifestId: string;
  /** Builds a `pack://<packId>/<relPath>` URI for bundled images or SVGs. */
  assetUrl(relPath: string): string;
}

// ---------------------------------------------------------------------------
// 4. Async Host Capabilities (`timers`, `proc`, `http`, `fs`, `dbus`, `launcher`)
// ---------------------------------------------------------------------------

interface DenialTimersApi {
  /** Repeats callback (clamped min 100ms, max 16 active timers per pack). */
  setInterval(ms: number, cb: (timerId: string) => void): string;
  setTimeout(ms: number, cb: (timerId: string) => void): string;
  clear(timerId: string): void;
}

interface ProcExecOptions {
  timeoutMs?: number;
  stdin?: string;
}

interface ProcExecResult {
  ok: boolean;
  exitCode: number;
  stdout: string;
}

interface ProcSpawnOptions {
  onLine?: (line: string) => void;
  onStderr?: (line: string) => void;
  onExit?: (info: { exitCode: number; error?: string }) => void;
}

interface ProcSpawnHandle {
  readonly id: string;
  kill(): void;
}

interface DenialProcApi {
  /** Requires `system.exec`. Runs a detached subprocess with bounded output. */
  exec(command: string, args?: string[], opts?: ProcExecOptions): Promise<ProcExecResult>;
  /** Requires `system.exec`. Spawns a tethered streaming subprocess (max 4 per pack). */
  spawn(command: string, args?: string[], opts?: ProcSpawnOptions): ProcSpawnHandle;
  kill(idOrHandle: string | ProcSpawnHandle): void;
}

interface HttpFetchOptions {
  method?: string;
  headers?: Record<string, string>;
  body?: string;
  timeoutMs?: number;
}

interface HttpFetchResult {
  ok: boolean;
  status: number;
  body: string;
  headers: Record<string, string>;
  truncated?: boolean;
}

interface HttpStreamOptions {
  method?: string;
  headers?: Record<string, string>;
  body?: string;
  onEvent?: (event: { event: string; data: string; id?: string }) => void;
  onMessage?: (event: { event: string; data: string; id?: string }) => void;
  onError?: (error: string) => void;
  onClose?: () => void;
}

interface DisposableHandle {
  readonly id: string;
  close(): void;
}

interface DenialHttpApi {
  /**
   * Requires `network.http` (plus `network.localhost` for loopback targets).
   * Enforces SSRF IP filtering and bounded 512 KiB responses.
   */
  fetch(url: string, opts?: HttpFetchOptions): Promise<HttpFetchResult>;
  /** Requires `network.http` (plus `network.localhost` for loopback SSE streams). */
  stream(url: string, opts?: HttpStreamOptions): DisposableHandle;
}

interface FsStatResult {
  ok: boolean;
  exists: boolean;
  type?: 'file' | 'dir' | 'missing';
  size?: number;
  modifiedMs?: number;
  error?: string;
}

interface DenialFsApi {
  /** Relative paths stay sandboxed in `script_data/<packId>/`; `/` or `~/` require `fs.read` / `fs.write`. */
  readText(path: string): Promise<{ ok: boolean; text?: string; error?: string }>;
  writeText(path: string, text: string): Promise<{ ok: boolean; bytes?: number; error?: string }>;
  exists(path: string): Promise<{ ok: boolean; exists?: boolean; error?: string }>;
  stat(path: string): Promise<FsStatResult>;
  listDir(path: string): Promise<{ ok: boolean; entries?: string[]; error?: string }>;
  mkdir(path: string): Promise<{ ok: boolean; error?: string }>;
  remove(path: string): Promise<{ ok: boolean; error?: string }>;
  watch(path: string, cb: (event: { type: string; path: string }) => void): DisposableHandle;
}

interface DbusCallOptions {
  bus?: 'session' | 'system';
  destination?: string;
  dest?: string;
  path: string;
  interface?: string;
  iface?: string;
  method: string;
  signature?: string;
  args?: string[];
  timeoutMs?: number;
}

interface DbusWatchOptions {
  bus?: 'session' | 'system';
  sender?: string;
  path?: string;
  interface?: string;
  member?: string;
  onSignal?: (line: string) => void;
}

interface DenialDbusApi {
  /** Requires `system.dbus`. */
  call(opts: DbusCallOptions): Promise<{ ok: boolean; exitCode?: number; stdout?: string; error?: string }>;
  /** Requires `system.dbus`. */
  watchSignal(opts: DbusWatchOptions, cb?: (line: string) => void): DisposableHandle;
}

interface LauncherSearchItem {
  id: string;
  name: string;
  subtitle?: string;
  icon?: string;
  /** Optional canonical action ID dispatched on activation (e.g. `clipboard.set_text`). */
  actionId?: string;
  params?: Record<string, unknown>;
  /** Optional JS callback invoked when the user activates this result. */
  onActivate?: (params: Record<string, unknown>) => void;
}

type LauncherSearchFn = (query: string, ctx: DenialScriptContext) => LauncherSearchItem[];
type LauncherActivateFn = (payload: { itemId?: string; params?: Record<string, unknown> }) => void;

interface DenialLauncherApi {
  register(
    searchOrConfig:
      | LauncherSearchFn
      | { search: LauncherSearchFn; onActivate?: LauncherActivateFn },
    onActivate?: LauncherActivateFn,
  ): void;
}

// ---------------------------------------------------------------------------
// 5. Declarative UI (`ui.*`), Canvas Commands, Drag & Drop, and Manifest v1
// ---------------------------------------------------------------------------

type UiColorRole =
  | 'primary'
  | 'secondary'
  | 'accent'
  | 'muted'
  | 'danger'
  | 'ok'
  | 'warning'
  | 'surface'
  | 'glass'
  | 'transparent'
  | (string & {});

interface UiContextMenuItem {
  divider?: boolean;
  kind?: 'divider';
  label?: string;
  zhLabel?: string;
  icon?: string;
  danger?: boolean;
  enabled?: boolean;
  action?: UiActionRef;
  onTap?: UiActionRef;
}

interface UiShortcutSpec {
  keys?: string;
  key?: string;
  action?: UiActionRef;
  onTrigger?: UiActionRef;
  handler?: UiActionRef;
}

interface UiDragSourceSpec {
  /** Clipboard history item ID for native Wayland compositor drag (`clipboard.start_drag`). */
  clipboardItemId?: number;
  /** Text, URI, or path copied on pointer press (`clipboard.set_text`). */
  text?: string;
  uri?: string;
  path?: string;
}

interface UiDropEventPayload {
  mimeType: string;
  text?: string;
  uris: string[];
  paths: string[];
  byteLength: number;
}

interface UiAnimateSpec {
  durationMs?: number;
  curve?: 'linear' | 'easeOut' | 'easeInOut' | 'spring' | string;
}

type UiCanvasCommand =
  | { kind: 'save' | 'restore' }
  | { kind: 'translate'; dx?: number; dy?: number; x?: number; y?: number }
  | { kind: 'rotate'; angle?: number; radians?: number; deg?: number }
  | { kind: 'scale'; sx?: number; sy?: number; x?: number; y?: number; scale?: number }
  | { kind: 'clipRect'; x?: number; y?: number; w?: number; h?: number; width?: number; height?: number }
  | { kind: 'clipRRect'; x?: number; y?: number; w?: number; h?: number; width?: number; height?: number; r?: number; radius?: number }
  | { kind: 'line'; x1: number; y1: number; x2: number; y2: number; stroke?: string; color?: string; strokeWidth?: number; cap?: 'round' | 'butt' | 'square'; opacity?: number }
  | { kind: 'rect'; x?: number; y?: number; w?: number; h?: number; width?: number; height?: number; fill?: string; stroke?: string; color?: string; strokeWidth?: number; opacity?: number }
  | { kind: 'rrect'; x?: number; y?: number; w?: number; h?: number; width?: number; height?: number; r?: number; radius?: number; fill?: string; stroke?: string; color?: string; strokeWidth?: number; opacity?: number }
  | { kind: 'circle'; x: number; y: number; r?: number; radius?: number; fill?: string; stroke?: string; color?: string; strokeWidth?: number; opacity?: number }
  | { kind: 'arc'; x?: number; y?: number; w?: number; h?: number; width?: number; height?: number; startAngle: number; sweepAngle: number; useCenter?: boolean; fill?: string; stroke?: string; color?: string; strokeWidth?: number; cap?: 'round' | 'butt' | 'square'; opacity?: number }
  | { kind: 'cubic'; x1: number; y1: number; cx1: number; cy1: number; cx2: number; cy2: number; x2: number; y2: number; fill?: string; stroke?: string; color?: string; strokeWidth?: number; opacity?: number }
  | { kind: 'path'; points?: Array<[number, number] | { x: number; y: number }>; ops?: Array<Record<string, unknown>>; close?: boolean; fill?: string; stroke?: string; color?: string; strokeWidth?: number; opacity?: number }
  | { kind: 'linearGradient'; x?: number; y?: number; w?: number; h?: number; width?: number; height?: number; x1?: number; y1?: number; x2?: number; y2?: number; r?: number; radius?: number; colors: string[]; stops?: number[] }
  | { kind: 'radialGradient'; x?: number; y?: number; r?: number; radius?: number; colors: string[]; stops?: number[] }
  | { kind: 'text'; text: string; x: number; y: number; color?: string; fill?: string; fontSize?: number; fontWeight?: 'normal' | 'medium' | 'bold'; tabularFigures?: boolean; align?: 'left' | 'center' | 'right' | 'end'; valign?: 'top' | 'middle' | 'center' | 'bottom'; maxWidth?: number; ellipsis?: string }
  | { kind: 'image'; src?: string; url?: string; path?: string; x?: number; y?: number; w?: number; h?: number; width?: number; height?: number; fit?: 'cover' | 'contain' | 'fill' | 'fitWidth' | 'fitHeight'; opacity?: number };

interface UiNodeProps {
  id?: string;
  keyExpr?: string;
  text?: string;
  label?: string;
  zhText?: string;
  zhLabel?: string;
  icon?: string;
  imageUrl?: string;
  valueExpr?: string;
  seriesExpr?: string;
  seriesExprs?: string[];
  seriesColors?: string[];
  barStyle?: string;
  orientation?: 'horizontal' | 'vertical';
  fontWeight?: 'thin' | 'light' | 'normal' | 'medium' | 'semibold' | 'bold' | string;
  fontSize?: number;
  letterSpacing?: number;
  maxLines?: number;
  tabularFigures?: boolean;
  colorRole?: UiColorRole;
  color?: UiColorRole;
  bgRole?: UiColorRole;
  bg?: UiColorRole;
  borderColorRole?: UiColorRole;
  borderColor?: UiColorRole;
  customColorRgb?: number;
  customBgRgb?: number;
  borderWidth?: number;
  glassProfile?: string;
  shape?: string;
  align?: 'start' | 'center' | 'end' | 'stretch' | 'spaceBetween' | 'spaceAround' | 'spaceEvenly';
  visibleWhen?: string;
  atomId?: string;
  atomOptions?: Record<string, unknown>;
  maxValue?: number;
  quarterTurns?: number;
  radius?: number;
  padding?: number;
  gap?: number;
  width?: number;
  height?: number;
  maxHeight?: number;
  flex?: number;
  columns?: number;
  opacity?: number;
  translateX?: number;
  translateY?: number;
  scale?: number;
  rotation?: number;
  placeholder?: string;
  value?: string;
  selectedValue?: string;
  direction?: 'vertical' | 'horizontal';
  tooltip?: string;
  multiline?: boolean;
  readOnly?: boolean;
  autofocus?: boolean;
  obscureText?: boolean;
  stickToBottom?: boolean;
  mimeTypes?: string[];
  options?: Array<Record<string, unknown>>;
  dragSource?: UiDragSourceSpec;
  animate?: UiAnimateSpec;
  commands?: UiCanvasCommand[];
  onTap?: UiActionRef;
  onSecondaryTap?: UiActionRef;
  onMiddleTap?: UiActionRef;
  onDoubleTap?: UiActionRef;
  onLongPress?: UiActionRef;
  onChanged?: UiActionRef;
  onScrollUp?: UiActionRef;
  onScrollDown?: UiActionRef;
  onSubmit?: UiActionRef;
  onHoverEnter?: UiActionRef;
  onHoverExit?: UiActionRef;
  onDrop?: UiActionRef;
  onPointerDown?: UiActionRef;
  onPointerMove?: UiActionRef;
  onPointerUp?: UiActionRef;
  onHover?: UiActionRef;
  contextMenu?: UiContextMenuItem[];
  shortcuts?: UiShortcutSpec[];
  children?: UiChild[];
  popoverContent?: UiNode;
  itemTemplate?: UiNode;
}

interface UiNode extends UiNodeProps {
  id: string;
  kind: string;
}

type UiChild = UiNode | string | number | false | null | undefined;

type SurfaceRole =
  | 'bar'
  | 'dock'
  | 'panel'
  | 'drawer'
  | 'island'
  | 'desktopLayer'
  | 'osd'
  | 'screenCorners';

type SurfaceLayer = 'desktop' | 'desktopControls' | 'aboveWindows' | 'overlay';

type SurfaceAnchor =
  | 'topLeading'
  | 'topCenter'
  | 'topTrailing'
  | 'bottomLeading'
  | 'bottomCenter'
  | 'bottomTrailing'
  | 'leftFullHeight'
  | 'rightFullHeight'
  | 'leftCenter'
  | 'rightCenter'
  | 'center'
  | 'fullScreen';

type SurfaceMaterial =
  | 'inherit'
  | 'liquidGlass'
  | 'blur'
  | 'solid'
  | 'translucent'
  | 'frameless'
  | 'wallpaperAdaptive';

type SurfaceEdge = 'top' | 'bottom' | 'left' | 'right';
type EdgeAttachment = 'none' | 'topEdge' | 'bottomEdge' | 'leftEdge' | 'rightEdge';

interface SurfaceInsets {
  top?: number;
  right?: number;
  bottom?: number;
  left?: number;
}

interface SurfaceOutputSelector {
  scope?: 'all' | 'primary' | 'active' | 'include' | 'exclude';
  names?: string[];
  showOnLastDisplay?: boolean;
  hideOnLastDisplay?: boolean;
}

interface SurfacePlacementSpec {
  mode?: 'edge' | 'anchor' | 'relative';
  edge?: SurfaceEdge;
  order?: number;
  thickness?: number;
  lengthMode?: 'full' | 'content' | 'percent';
  lengthPercent?: number;
  align?: 'start' | 'center' | 'end';
  anchor?: SurfaceAnchor;
  anchorToTrigger?: boolean;
  xNorm?: number;
  yNorm?: number;
  pivotX?: number;
  pivotY?: number;
  offsetX?: number;
  offsetY?: number;
  coordSpace?: 'workArea' | 'output';
  clampToBounds?: boolean;
  width?: number;
  height?: number;
  maxWidth?: number;
  maxHeight?: number;
  insets?: SurfaceInsets;
}

interface SurfaceChromeSpec {
  material?: SurfaceMaterial;
  cornerRadius?: number;
  concaveRadius?: number;
  padding?: number;
  edgeAttachment?: EdgeAttachment;
  scrimOpacity?: number;
  motion?: 'subtle' | 'springPop' | 'edgeSlide' | 'none' | string;
}

interface SurfaceLifecycleSpec {
  reserveWorkArea?: boolean;
  workAreaStackMode?: 'stack' | 'max';
  autoHide?: boolean | 'never' | 'always' | 'smart' | 'dodge';
  hideOnFullscreen?: boolean;
  showInOverview?: boolean;
  showOnDesktop?: boolean;
  occupiesDesktop?: boolean;
  clickThrough?: boolean;
  dismissOnOutsideTap?: boolean;
}

interface SurfaceSubpageSpec {
  id: string;
  title: string;
  zhTitle?: string;
  width?: number;
  root: UiNode;
}

interface SurfaceSpecInput {
  id?: string;
  slot?: string;
  role?: SurfaceRole;
  layer?: SurfaceLayer;
  enabled?: boolean;
  outputs?: SurfaceOutputSelector;
  placement?: SurfacePlacementSpec;
  chrome?: SurfaceChromeSpec;
  lifecycle?: SurfaceLifecycleSpec;
  /** Convenience shorthand properties copied into placement / chrome / lifecycle. */
  width?: number;
  height?: number;
  maxWidth?: number;
  maxHeight?: number;
  insets?: SurfaceInsets;
  anchor?: SurfaceAnchor;
  edge?: SurfaceEdge;
  thickness?: number;
  xNorm?: number;
  yNorm?: number;
  pivotX?: number;
  pivotY?: number;
  material?: SurfaceMaterial;
  cornerRadius?: number;
  concaveRadius?: number;
  padding?: number;
  edgeAttachment?: EdgeAttachment;
  motion?: string;
  scrimOpacity?: number;
  reserveWorkArea?: boolean;
  clickThrough?: boolean;
  dismissOnOutsideTap?: boolean;
  autoHide?: boolean;
  hideOnFullscreen?: boolean;
  config?: Record<string, unknown>;
  states?: Record<string, UiNode>;
  subpages?: Record<string, SurfaceSubpageSpec>;
  perOutputOverrides?: Record<string, Record<string, unknown>>;
  root: UiNode;
}

interface ScreenCornersSpec {
  enabled?: boolean;
  radius?: number;
  colorArgb?: number;
  opacity?: number;
  outputs?: SurfaceOutputSelector;
}

interface ScreenFrameSpec {
  enabled?: boolean;
  thickness?: number;
  top?: number;
  right?: number;
  bottom?: number;
  left?: number;
  innerRadius?: number;
  colorArgb?: number;
  opacity?: number;
  outputs?: SurfaceOutputSelector;
}

interface ShellManifestInput {
  schemaVersion?: 1;
  id?: string;
  name?: string;
  zhName?: string;
  look?: string;
  appearance?: Record<string, unknown>;
  fallbackManifestId?: string;
  defaults?: Record<string, unknown>;
  screenCorners?: ScreenCornersSpec;
  screenFrame?: ScreenFrameSpec;
  dataSources?: Array<Record<string, unknown>>;
  settingsSchema?: SettingSchemaOption[];
  settingsBlueprint?: SettingsBlueprintSpec;
  surfaces: SurfaceSpecInput[];
}

interface DashTabSpec {
  id: string;
  label?: string;
  zhLabel?: string;
  title?: string;
  zhTitle?: string;
  root?: UiNode;
  content?: UiNode;
}

interface WidgetPackRenderResult {
  surfaces?: SurfaceSpecInput[];
  dashTabs?: Array<DashTabSpec | UiNode>;
}

interface DenialUiApi {
  row(childrenOrProps?: UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  column(childrenOrProps?: UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  stack(childrenOrProps?: UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  grid(childrenOrProps?: UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  scroll(childrenOrProps?: UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  dropZone(childrenOrProps?: UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  list(childrenOrProps?: UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  tabs(childrenOrProps?: UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  expandable(childrenOrProps?: UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  tileGrid(childrenOrProps?: UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  card(childOrChildrenOrProps?: UiNode | UiChild[] | UiNodeProps, props?: UiNodeProps): UiNode;
  text(textOrProps: string | number | UiNodeProps, props?: UiNodeProps): UiNode;
  icon(nameOrProps: string | UiNodeProps, props?: UiNodeProps): UiNode;
  image(urlOrProps: string | UiNodeProps, props?: UiNodeProps): UiNode;
  spacer(flexOrProps?: number | UiNodeProps): UiNode;
  divider(props?: UiNodeProps): UiNode;
  button(labelOrProps: string | UiNodeProps, props?: UiNodeProps): UiNode;
  input(props?: UiNodeProps): UiNode;
  markdown(textOrProps: string | UiNodeProps, props?: UiNodeProps): UiNode;
  select(props?: UiNodeProps): UiNode;
  canvas(props?: UiNodeProps): UiNode;
  toggle(props?: UiNodeProps): UiNode;
  slider(props?: UiNodeProps): UiNode;
  ring(props?: UiNodeProps): UiNode;
  bar(props?: UiNodeProps): UiNode;
  chart(props?: UiNodeProps): UiNode;
  popover(props?: UiNodeProps): UiNode;
  atom(atomIdOrProps: string | UiNodeProps, optsOrProps?: Record<string, unknown>): UiNode;
  surface(spec: SurfaceSpecInput): SurfaceSpecInput;
  manifest(spec: ShellManifestInput): ShellManifestInput;
}

// ---------------------------------------------------------------------------
// 6. Script Context, Module Export Contract & Runtime Globals
// ---------------------------------------------------------------------------

interface DenialScriptContext {
  readonly bus: DenialBusApi;
  readonly actions: DenialActionsApi;
  readonly settings: DenialSettingsApi;
  readonly state: DenialStateApi;
  readonly storage: DenialStorageApi;
  readonly timers: DenialTimersApi;
  readonly proc: DenialProcApi;
  readonly http: DenialHttpApi;
  readonly fs: DenialFsApi;
  readonly dbus: DenialDbusApi;
  readonly launcher: DenialLauncherApi;
  readonly ui: DenialUiApi;
  readonly pack: DenialPackMeta;
  readonly busData: ShellBusSnapshot;
  readonly settingsData: Record<string, unknown>;
  readonly output: Record<string, unknown> | null;
  readonly outputs: Record<string, Record<string, unknown>>;
}

type DenialPackRenderFn = (
  ctx: DenialScriptContext,
) => ShellManifestInput | WidgetPackRenderResult | SurfaceSpecInput[] | SurfaceSpecInput | UiNode | null | void;

interface DenialPackModuleExports {
  render?: DenialPackRenderFn;
  actions?: Record<string, (params: Record<string, unknown>) => void>;
  launcher?: LauncherSearchFn | { search: LauncherSearchFn; onActivate?: LauncherActivateFn };
  onInit?: (ctx: DenialScriptContext) => void;
  onBeforeReload?: (ctx: DenialScriptContext) => void;
  onUnload?: (ctx: DenialScriptContext) => void;
}

declare global {
  const bus: DenialBusApi;
  const actions: DenialActionsApi;
  const settings: DenialSettingsApi;
  const state: DenialStateApi;
  const storage: DenialStorageApi;
  const timers: DenialTimersApi;
  const proc: DenialProcApi;
  const http: DenialHttpApi;
  const fs: DenialFsApi;
  const dbus: DenialDbusApi;
  const launcher: DenialLauncherApi;
  const ui: DenialUiApi;
  const console: {
    log(...args: unknown[]): void;
    info(...args: unknown[]): void;
    warn(...args: unknown[]): void;
    error(...args: unknown[]): void;
  };

  /** Relative CommonJS loader restricted to files inside the current pack root. */
  function require<T = unknown>(relativePath: `./${string}` | `../${string}`): T;
  const module: { exports: DenialPackRenderFn | DenialPackModuleExports | Record<string, unknown> };
  const exports: Record<string, unknown>;

  function onInit(cb: (ctx: DenialScriptContext) => void): void;
  function onBeforeReload(cb: (ctx: DenialScriptContext) => void): void;
  function onUnload(cb: (ctx: DenialScriptContext) => void): void;
}

export {};
