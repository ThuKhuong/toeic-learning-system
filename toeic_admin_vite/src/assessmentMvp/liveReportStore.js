// Framework-free request lifecycle; tests use memory responses and a controlled clock.
export function createLiveReportStore({ request, onState, getSession = () => '',
  visible = () => true, subscribe = () => () => {},
  setTimer = setTimeout, clearTimer = clearTimeout, interval = 10000 }) {
  let state = { learners: [], selected: null, report: null, busy: false, error: '' };
  let sequence = 0, stopped = true, pending = false, controller, timer, unsubscribe;
  let session = getSession();
  const emit = patch => { state = { ...state, ...patch }; onState(state); };
  const schedule = () => {
    clearTimer(timer);
    if (!stopped && visible()) timer = setTimer(() => refresh(), interval);
  };
  const validSource = data => {
    if (data?.source?.database !== 'toeic_learning_system' || data.source.mode !== 'live_readonly') {
      throw Error('Báo cáo không đến từ database toeic_learning_system đã xác minh.');
    }
  };
  async function refresh({ force = false } = {}) {
    if (stopped || !visible() || (pending && !force)) return;
    clearTimer(timer); controller?.abort();
    const generation = ++sequence;
    controller = new AbortController(); const signal = controller.signal;
    const currentSession = getSession();
    if (session !== currentSession) {
      session = currentSession; emit({ learners: [], selected: null, report: null, error: '' });
    }
    pending = true; emit({ busy: true, error: '' });
    const current = () => !stopped && generation === sequence && !signal.aborted;
    try {
      const list = await request('/learners', signal);
      if (!current()) return;
      if (getSession() !== currentSession) throw Error('Phiên đăng nhập đã đổi. Hãy tải lại báo cáo.');
      validSource(list);
      if (!Array.isArray(list.learners)) throw Error('Danh sách người học không hợp lệ.');
      const selected = list.learners.some(u => u.user_id === state.selected) ? state.selected : list.learners[0]?.user_id ?? null;
      emit({ learners: list.learners, selected, ...(selected !== state.selected ? { report: null } : {}) });
      if (selected == null) { emit({ report: null }); return; }
      const report = await request(`/learners/${selected}`, signal);
      if (!current()) return;
      if (getSession() !== currentSession) throw Error('Phiên đăng nhập đã đổi. Hãy tải lại báo cáo.');
      validSource(report);
      if (report?.learner?.user_id !== selected || report.parts?.length !== 7 ||
          new Set(report.parts.map(p => p.part)).size !== 7 || report.parts.some(p => !Number.isInteger(p.part) || p.part < 1 || p.part > 7)) {
        throw Error('Báo cáo trả về không đúng người học hoặc thiếu Part.');
      }
      emit({ report, error: '' });
    } catch (error) {
      if (!current()) return;
      emit({ report: null, ...(getSession() !== currentSession ? { learners: [], selected: null } : {}),
        error: error.message || 'Không kết nối được API báo cáo.' });
    } finally {
      if (current()) { pending = false; emit({ busy: false }); schedule(); }
    }
  }
  return {
    start() {
      stopped = false;
      unsubscribe = subscribe(() => {
        if (!visible()) { clearTimer(timer); controller?.abort(); sequence++; pending = false; emit({ busy: false }); }
        else refresh({ force: true });
      });
      refresh();
    },
    select(id) {
      if (!state.learners.some(u => u.user_id === id)) return;
      controller?.abort(); sequence++; pending = false;
      emit({ selected: id, report: null, error: '' }); refresh({ force: true });
    },
    reload() { return refresh({ force: true }); },
    stop() { stopped = true; controller?.abort(); sequence++; clearTimer(timer); unsubscribe?.(); },
  };
}
