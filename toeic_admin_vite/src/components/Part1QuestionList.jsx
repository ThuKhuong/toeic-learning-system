import { useEffect, useRef, useState } from 'react';
import { AutoComplete, Button, Form, Image, Modal, Input, Popconfirm, Select, Space, Table, Tag, Tooltip, message } from 'antd';
import { EditOutlined } from '@ant-design/icons';
import './Part1QuestionList.css';
import api from '../services/api';
import { listeningService } from '../services';

export default function Part1QuestionList({ questions, loading, resolveMediaUrl, onDelete, onPlay, onRefresh, part = 1 }) {
  const [selected, setSelected] = useState([]);
  const [assignOpen, setAssignOpen] = useState(false);
  const [assignName, setAssignName] = useState('');
  const [sources, setSources] = useState([]);
  const [saving, setSaving] = useState(false);
  const [search, setSearch] = useState('');
  const [expanded, setExpanded] = useState([]);
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(10);
  const [editingQ, setEditingQ] = useState(null);
  const [editSaving, setEditSaving] = useState(false);
  const [editForm] = Form.useForm();
  const activeAudio = useRef(null);
  useEffect(() => () => { activeAudio.current?.pause(); }, []);
  const openEdit = q => {
    if (q.test_id) {
      Modal.error({
        title: 'Không thể sửa câu hỏi',
        content: `Câu hỏi này đang nằm trong bài thi "${q.test_name || 'N/A'}" (ID: ${q.test_id}). Vui lòng gỡ câu hỏi khỏi bài thi trước khi sửa.`,
        okText: 'Đã hiểu',
      });
      return;
    }
    setEditingQ(q);
    editForm.setFieldsValue({
      correct_answer: q.correct_answer || 'A',
      explanation: q.explanation || '',
    });
  };
  const saveEdit = async () => {
    if (!editingQ) return;
    try {
      const values = await editForm.validateFields();
      setEditSaving(true);
      const labels = part === 2 ? ['A', 'B', 'C'] : ['A', 'B', 'C', 'D'];
      const existingChoices = Array.isArray(editingQ.choices) ? editingQ.choices : [];
      const choices = labels.map(label => {
        const found = existingChoices.find(c => String(c.choice_label).trim().toUpperCase() === label);
        return { label, text: found?.choice_text || label };
      });
      await listeningService.updateQuestion(editingQ.question_id, {
        correct_answer: values.correct_answer,
        explanation: values.explanation?.trim() || null,
        choices,
      });
      message.success('Đã cập nhật câu hỏi');
      setEditingQ(null);
      editForm.resetFields();
      onRefresh?.();
    } catch (e) {
      if (e?.errorFields) return;
      const errorMsg = e?.response?.data?.error || e?.message || 'Cập nhật câu hỏi thất bại';
      const code = e?.response?.data?.code;
      if (code === 'HAS_ATTEMPTS' || errorMsg.includes('đang được sử dụng trong đề thi') || errorMsg.includes('đã có lượt làm bài')) {
        Modal.error({ title: 'Không thể sửa câu hỏi', content: errorMsg, okText: 'Đã hiểu' });
      } else {
        message.error(errorMsg);
      }
    } finally {
      setEditSaving(false);
    }
  };
  const filtered = questions.filter(q =>
    `${q.question_id} ${q.source_question_number || q.order_in_test || ''} ${q.explanation || ''}`.toLocaleLowerCase().includes(search.trim().toLocaleLowerCase()));
  const columns = [
    { title: 'Câu hỏi', key: 'question', width: 115, render: (_, q) => <div><strong>Câu {q.source_question_number || q.order_in_test || '—'}</strong></div> },
    ...(part === 1 ? [{ title: 'Hình ảnh', key: 'image', width: 170, render: (_, q) => q.image_url ? <Image src={resolveMediaUrl(q.image_url)} alt={`Ảnh câu ${q.source_question_number || q.order_in_test || q.question_id}`} width={140} height={88} style={{ objectFit: 'contain', borderRadius: 6, background: '#f3f5f6' }} /> : <Tag color="error">Thiếu ảnh</Tag> }] : []),
    { title: 'Bộ đề', dataIndex: 'source_set', key: 'source_set', width: 170, render: value => value || <span className="part1-list__muted">Chưa phân bộ</span> },
    { title: 'Bài nghe', key: 'audio', width: 280, render: (_, q) => q.audio_url ? <audio controls preload="none" src={resolveMediaUrl(q.audio_url)} aria-label={`Bài nghe câu ${q.source_question_number || q.order_in_test || q.question_id}`} onPlay={e => { onPlay(); if (activeAudio.current && activeAudio.current !== e.currentTarget) activeAudio.current.pause(); activeAudio.current = e.currentTarget; }} onError={() => message.error('Không thể tải bài nghe. Vui lòng kiểm tra file audio.')} /> : <Tag color="error">Thiếu audio</Tag> },
    { title: 'Đáp án', key: 'answer', width: 85, align: 'center', render: (_, q) => <Tag color="green">{q.correct_answer || '—'}</Tag> },
    { title: 'Lời thoại / bản dịch', key: 'explanation', width: 190, render: (_, q) => q.explanation?.trim() ? <Button type="link" onClick={() => setExpanded(prev => prev.includes(q.question_id) ? prev.filter(id => id !== q.question_id) : [...prev, q.question_id])}>{expanded.includes(q.question_id) ? 'Thu gọn lời giải' : 'Xem lời giải & bản dịch'}</Button> : <span className="part1-list__muted">Chưa có lời giải</span> },
    { title: '', key: 'action', width: 110, align: 'right', render: (_, q) => {
      const locked = !!q.test_id;
      const lockTip = locked ? `Không thể sửa/xóa: đang dùng trong đề "${q.test_name || 'N/A'}"` : '';
      return <Space size={4} wrap={false} style={{ whiteSpace: 'nowrap' }}>
        <Tooltip title={locked ? lockTip : 'Sửa câu hỏi'}>
          <span><Button size="small" type="text" icon={<EditOutlined />} aria-label="Sửa câu hỏi" disabled={locked} onClick={() => openEdit(q)} /></span>
        </Tooltip>
        <Popconfirm title="Xóa câu hỏi này?" description="Câu hỏi sẽ bị xóa khỏi ngân hàng Listening." okText="Xóa" cancelText="Hủy" disabled={locked} onConfirm={() => onDelete(q.question_id, part)}>
          <Button danger size="small" disabled={locked} title={locked ? lockTip : 'Xóa câu hỏi'}>Xóa</Button>
        </Popconfirm>
      </Space>;
    } },
  ];
  return <div className="part1-list">
    <Space wrap className="part1-list__filters">
      <Input.Search allowClear placeholder="Tìm mã câu, lời thoại hoặc bản dịch" value={search} onChange={e => { setSearch(e.target.value); setPage(1); }} style={{ width: 300, maxWidth: '100%' }} />
      <Button disabled={!selected.length} onClick={async () => { setAssignOpen(true); try { setSources(await api.get('/admin/listening/source-sets')); } catch { message.error('Không thể tải bộ đề'); } }}>Gán bộ đề ({selected.length})</Button>
      <span className="part1-list__muted">{filtered.length} câu</span>
    </Space>
    <Table rowSelection={{ selectedRowKeys: selected, onChange: setSelected }} size="small" rowKey="question_id" dataSource={filtered} columns={columns} loading={loading} scroll={{ x: part === 1 ? 950 : 780 }}
      pagination={{ current: page, pageSize, pageSizeOptions: [10, 20, 50], showSizeChanger: true, hideOnSinglePage: false, locale: { items_per_page: '/ trang' }, onChange: (nextPage, nextSize) => { setPage(nextSize === pageSize ? nextPage : 1); setPageSize(nextSize); setExpanded([]); activeAudio.current?.pause(); }, showTotal: total => `${total} câu hỏi` }}
      expandable={{ expandedRowKeys: expanded, onExpandedRowsChange: setExpanded, showExpandColumn: false, expandedRowRender: q => <div className="part1-list__explanation"><strong>Lời thoại, bản dịch và lời giải · Câu {q.source_question_number || q.order_in_test || q.question_id}</strong><div>{q.explanation}</div></div> }}
      locale={{ emptyText: questions.length ? 'Không tìm thấy câu phù hợp.' : `Chưa có câu hỏi Part ${part}. Nhập Excel và audio${part === 1 ? ', ảnh' : ''} để bắt đầu.` }} />
    <Modal title="Gán các câu đã chọn vào bộ đề" open={assignOpen} onCancel={() => { if(!saving) setAssignOpen(false); }} okText="Gán bộ đề" cancelText="Hủy" confirmLoading={saving} okButtonProps={{ disabled: !assignName.trim() }} onOk={async () => {
      setSaving(true);
      try { await api.post('/admin/listening/source-sets/assign', { question_ids: selected, source_set: assignName }); setSelected([]); setAssignOpen(false); message.success('Đã gán bộ đề'); onRefresh?.(); }
      catch(e) { message.error(e.message); } finally { setSaving(false); }
    }}><p>Đã chọn {selected.length} câu. Giữ nguyên số câu, audio và lời giải.</p><AutoComplete style={{ width: '100%' }} value={assignName} onChange={setAssignName} options={sources.map(value => ({ value }))} placeholder="Chọn hoặc nhập tên bộ đề" /></Modal>
    <Modal title={`Sửa câu hỏi Part ${part}${editingQ ? ` · Câu ${editingQ.source_question_number || editingQ.order_in_test || editingQ.question_id}` : ''}`} open={!!editingQ} onCancel={() => { if (!editSaving) setEditingQ(null); }} onOk={saveEdit} confirmLoading={editSaving} okText="Lưu thay đổi" cancelText="Hủy">
      <Form form={editForm} layout="vertical">
        <Form.Item name="correct_answer" label="Đáp án đúng" rules={[{ required: true, message: 'Vui lòng chọn đáp án đúng' }]}>
          <Select options={(part === 2 ? ['A', 'B', 'C'] : ['A', 'B', 'C', 'D']).map(v => ({ value: v, label: `Đáp án ${v}` }))} />
        </Form.Item>
        <Form.Item name="explanation" label="Lời thoại, bản dịch và lời giải">
          <Input.TextArea rows={6} placeholder="Nhập lời thoại A–D, bản dịch hoặc lời giải cho câu hỏi..." />
        </Form.Item>
      </Form>
    </Modal>
  </div>;
}
