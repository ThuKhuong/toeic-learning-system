// WEB ADMIN: IMPORT NHANH EXCEL + ZIP (LISTENING P1-4 & READING P6-7)
// Cho phép chọn tên bộ đề (source_set), kéo thả 1 file ZIP hoặc Excel + audio/ảnh,

import { useState } from 'react';
import { AutoComplete, Button, Modal, Upload, Alert, Table, Space, Form, Input, message } from 'antd';
import { PlusOutlined, InboxOutlined } from '@ant-design/icons';
import api from '../services/api';
import { listeningGroupLabel } from '../utils/listeningGroupLabel';

export default function QuickListeningImport({ part, onSuccess }) {
  const reading = [6,7].includes(part);
  const endpoint = reading ? 'questions' : 'listening';
  const [sourceSet, setSourceSet] = useState('');
  const [sources, setSources] = useState([]);
  const [createSourceOpen, setCreateSourceOpen] = useState(false);
  const [sourceForm] = Form.useForm();
  const [open, setOpen] = useState(false);
  const [files, setFiles] = useState([]);
  const [preview, setPreview] = useState(null);
  const [errors, setErrors] = useState([]);
  const [failure, setFailure] = useState('');
  const [busy, setBusy] = useState(false);
  const reset = () => { setPreview(null); setErrors([]); setFailure(''); };
  const normalizeSource = value => String(value || '').trim().replace(/\s+/g, ' ');
  const createSource = ({ name }) => {
    const value = normalizeSource(name);
    setSources(previous => [...previous, value].sort((a, b) => a.localeCompare(b, 'vi')));
    setSourceSet(value);
    reset();
    setCreateSourceOpen(false);
    sourceForm.resetFields();
  };
  // Gửi file Excel + media (hoặc ZIP) lên Backend:
  // action = 'preview' để kiểm tra lỗi & xem trước nhóm câu hỏi; action = 'commit' để lưu vào DB
  const send = async action => {
    setBusy(true); setFailure(''); setErrors([]);
    try {
      const body = new FormData();
      body.append('source_set', sourceSet.trim());
      files.forEach(f => body.append('files', f.originFileObj || f));
      const result = await api.post(`/admin/${endpoint}/quick-import/${part}/${action}`, body, { headers: { 'Content-Type': 'multipart/form-data' } });
      if (action === 'preview') setPreview(result);
      else { message.success(result.duplicate ? 'Bộ file này đã được nhập trước đó.' : `Đã nhập ${result.created} câu.`); setOpen(false); setFiles([]); reset(); onSuccess(); }
    } catch (e) { setPreview(null); setFailure(e.message); setErrors(e.response?.data?.errors || []); }
    finally { setBusy(false); }
  };
  const downloadErrors = () => {
    const text = [failure, ...errors.map(e => `${e.file || ''} | Sheet ${e.sheet || ''} | Dòng ${e.row || ''} | ${e.column || ''}: ${e.error || ''}`)].join('\n');
    const url = URL.createObjectURL(new Blob(['\uFEFF', text], { type: 'text/plain;charset=utf-8' }));
    const a = document.createElement('a'); a.href = url; a.download = 'loi-import.txt'; a.click(); URL.revokeObjectURL(url);
  };
  return <>
    <Button type="primary" onClick={async () => { setOpen(true); try { const savedSources = await api.get(`/admin/${endpoint}/source-sets`); setSources(previous => [...new Set([...savedSources, ...previous])].sort((a, b) => a.localeCompare(b, 'vi'))); } catch { message.error('Không thể tải danh sách bộ đề'); } }}>Nhập câu hỏi Part {part}</Button>
    <Modal className="quick-import" title={`Nhập câu hỏi Part ${part}`} open={open} width={900} onCancel={() => { if (!busy) setOpen(false); }} footer={[
      <Button key="preview" disabled={!files.length || !sourceSet.trim() || busy} onClick={() => send('preview')}>Kiểm tra và ghép file</Button>,
      <Button key="commit" type="primary" loading={busy} disabled={!preview || busy} onClick={() => send('commit')}>Nhập {preview?.total || 0} câu</Button>,
    ]}>
      <div className="import-progress" aria-label="Tiến trình nhập câu hỏi"><span className={!files.length ? 'is-current' : ''}><b>1</b>Chọn bộ & file</span><i /><span className={files.length && !preview ? 'is-current' : ''}><b>2</b>Kiểm tra dữ liệu</span><i /><span className={preview ? 'is-current' : ''}><b>3</b>Xác nhận nhập</span></div>
      <Space direction="vertical" style={{ width: '100%' }} size={20}>
        <div>
          <label htmlFor={`source-set-${part}`}>Bộ đề nguồn *</label>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginTop: 8 }}>
            <AutoComplete id={`source-set-${part}`} style={{ flex: '1 1 260px', minWidth: 0 }} value={sourceSet} options={sources.map(value => ({ value }))} filterOption={(input, option) => option.value.toLowerCase().includes(input.toLowerCase())} onChange={value => { setSourceSet(value); reset(); }} disabled={busy} placeholder="Chọn bộ đã có hoặc nhập tên mới, ví dụ ETS 2024 · Test 8" />
            <Button icon={<PlusOutlined />} disabled={busy} onClick={() => { sourceForm.setFieldsValue({ name: sourceSet }); setCreateSourceOpen(true); }}>Tạo bộ đề nguồn</Button>
          </div>
        </div>
        <details className="import-help"><summary>Quy cách Excel và cách đặt tên file</summary>
        <Alert type="info" message="Tự ghép file theo số câu" description={<>{reading ? part === 7 ? 'Excel có sheet questions: question_number, question_text, A, B, C, D, correct_answer, explanation (lời giải từng câu). Ảnh đoạn văn đặt tên theo nhóm, ví dụ 147-148.png, 149-150.png. Nhóm 2–5 câu; nhóm 2–3 ảnh dùng 5 câu và tên 176-180-1.png, 176-180-2.png. Thêm passage_translation (bản dịch) và passage_explanation (giải thích đoạn văn) ở một dòng trong nhóm; chỉ hiện sau khi nộp bài. Không cần sheet passages hay mã nhóm.' : 'Chỉ cần một sheet questions: question_number, A, B, C, D, correct_answer và explanation (tùy chọn). Ảnh đoạn văn đặt tên 131-134.png, 135-138.png… Hệ thống tự ghép 4 câu, không cần sheet passages, mã nhóm hay đường dẫn ảnh. Không cần nhập question_text. Nếu không dùng ảnh, thêm cột passage_text và dán đoạn văn ở một dòng của nhóm.' : part === 1 ? 'Excel chỉ bắt buộc question_number và correct_answer. Câu 1 tự ghép với 1.mp3 và 1.jpg (cũng nhận PNG, JPEG…). Mẫu có 3 cột: question_number, correct_answer, explanation. Nhập chung lời thoại A–D, bản dịch và lời giải vào explanation (tùy chọn), chỉ hiện sau khi nộp bài. Không cần cột A/B/C/D hay transcript; hệ thống tự tạo nhãn lựa chọn.' : part === 2 ? 'Excel có sheet questions với question_number, correct_answer (A/B/C) và explanation (tùy chọn). Câu 7 ghép với 7.mp3. Không cần ảnh hay cột A/B/C; hệ thống tự tạo nhãn lựa chọn. Lời thoại, bản dịch và lời giải nhập chung vào explanation.' : 'Excel có sheet questions và cột question_number. Audio đặt tên theo 3 câu liên tiếp, ví dụ 71-73.mp3. Part 4 không cần cột material_title; nhóm hiển thị theo số câu. Ảnh đặt tên theo nhóm để tự ghép.'} Chọn Excel và media hoặc một ZIP. Tối đa 50 file, 10 MB/file, tổng 50 MB. Có thể chọn file nhiều lần.</>} />
        </details>
        <a href={`/templates/toeic_${reading ? "reading" : "listening"}_part${part}_quick.${part === 6 ? "xlsx" : "zip"}?v=20261105`} download>Tải mẫu câu hỏi Part {part}</a>
        <Upload.Dragger multiple disabled={busy} accept={reading ? ".xlsx,.xls,.zip,.png,.jpg,.jpeg,.webp,.gif" : part === 2 ? ".xlsx,.xls,.zip,.mp3,.wav,.m4a,.ogg" : ".xlsx,.xls,.zip,.mp3,.wav,.m4a,.ogg,.png,.jpg,.jpeg,.webp,.gif"}
          fileList={files} beforeUpload={() => false} onChange={({ fileList }) => { setFiles(fileList); reset(); }}>
          <p className="ant-upload-drag-icon"><InboxOutlined /></p>
          <p className="import-upload-copy">Kéo thả file vào đây hoặc bấm để chọn</p>
          <p className="import-upload-hint">{reading ? "Excel và ảnh đoạn văn, hoặc một file ZIP" : "Excel và audio/ảnh, hoặc một file ZIP"} · Tối đa 50 MB</p>
        </Upload.Dragger>
        {failure && <Alert type="error" message={failure} />}
        {errors.length > 0 && <><Button onClick={downloadErrors}>Tải danh sách lỗi</Button><Table size="small" rowKey={(_, i) => i} dataSource={errors} pagination={{ pageSize: 8 }} scroll={{ x: 600 }} columns={[
          { title: 'File', dataIndex: 'file' }, { title: 'Sheet', dataIndex: 'sheet' }, { title: 'Dòng', dataIndex: 'row' }, { title: 'Cột', dataIndex: 'column' }, { title: 'Lỗi cần sửa', dataIndex: 'error' },
        ]} /></>}
        {preview && <><Alert type="success" message={`${preview.total} câu hợp lệ · ${preview.groups.length} ${reading ? "đoạn văn" : "nhóm audio"}. Chưa lưu; kiểm tra rồi bấm Nhập.`} />
          <Table size="small" rowKey="group" dataSource={preview.groups} pagination={{ pageSize: 8 }} scroll={{ x: 600 }} columns={[
            { title: 'Nhóm', render: (_, group) => part === 4 ? listeningGroupLabel(group, part) : group.title }, ...(!reading ? [{ title: 'Audio', dataIndex: 'audio' }] : []),
            ...([1,3,4,6,7].includes(part) ? [{ title: 'Ảnh', dataIndex: 'image' }] : []),
            { title: 'Câu hỏi', render: (_, r) => r.questions.map(q => <div key={q.row}>{part === 6 ? `Câu ${q.number}` : `${q.number}. ${q.text}`}</div>) },
          ]} /></>}
      </Space>
    </Modal>
    <Modal title="Tạo bộ đề nguồn" open={createSourceOpen} okText="Tạo và chọn" cancelText="Hủy" onOk={() => sourceForm.submit()} onCancel={() => { setCreateSourceOpen(false); sourceForm.resetFields(); }}>
      <Form form={sourceForm} layout="vertical" onFinish={createSource}>
        <Form.Item name="name" label="Tên bộ đề nguồn" rules={[
          { validator: (_, value) => {
            const name = normalizeSource(value);
            if (!name) return Promise.reject(new Error('Vui lòng nhập tên bộ đề nguồn.'));
            if (name.length > 150) return Promise.reject(new Error('Tên bộ đề tối đa 150 ký tự.'));
            if (sources.some(source => normalizeSource(source).toLocaleLowerCase() === name.toLocaleLowerCase())) return Promise.reject(new Error('Bộ đề này đã có. Hãy chọn trong danh sách bộ đề nguồn.'));
            return Promise.resolve();
          } },
        ]}>
          <Input autoFocus maxLength={150} placeholder="Ví dụ: ETS 2026 - Test 9" onPressEnter={event => { event.preventDefault(); sourceForm.submit(); }} />
        </Form.Item>
        <p style={{ color: '#7c8d99' }}>Bộ đề mới sẽ được chọn ngay và được lưu khi bạn nhập câu hỏi.</p>
      </Form>
    </Modal>
  </>;
}
