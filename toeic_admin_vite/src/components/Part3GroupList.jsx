import { useEffect, useRef, useState } from 'react';
import { Button, Card, Empty, Grid, Image, Input, Modal, Select, Space, Spin, Table, Tag, Tooltip, message } from 'antd';
import { DeleteOutlined, DownOutlined, EditOutlined, LeftOutlined, RightOutlined, SearchOutlined, UpOutlined } from '@ant-design/icons';
import './Part3GroupList.css';
import { listeningGroupLabel } from '../utils/listeningGroupLabel';
import { listeningService } from '../services';

const numberOf = (q, index) => q.source_question_number || q.order_in_test || index + 1;
const questionsOf = group => [...(group.questions || [])].sort((a, b) => numberOf(a, 0) - numberOf(b, 0));
const keyOf = group => group.material_id;

export default function Part3GroupList({ part = 3, groups, loading, resolveMediaUrl, onDelete, onPlay, onRefresh, importButton }) {
  const screens = Grid.useBreakpoint();
  const mobile = part === 4 && screens.md === false;
  const mobileGroups = useRef(new Map());
  const noun = part === 4 ? 'bài nói' : 'hội thoại';
  const title = part === 4 ? 'Bài nói' : 'Hội thoại';
  const [search, setSearch] = useState('');
  const [expanded, setExpanded] = useState([]);
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(10);
  const [editingGroup, setEditingGroup] = useState(null);
  const [editSaving, setEditSaving] = useState(false);
  const activeAudio = useRef(null);
  const openEditGroup = group => {
    const locked = !!(group.test_id || group.questions?.some(q => q.test_id));
    if (locked) {
      const testName = group.test_name || group.questions?.find(q => q.test_name)?.test_name || 'N/A';
      Modal.error({
        title: 'Không thể sửa nhóm',
        content: `Nhóm này đang nằm trong bài thi "${testName}". Vui lòng gỡ khỏi bài thi trước khi sửa.`,
        okText: 'Đã hiểu',
      });
      return;
    }
    const qs = questionsOf(group).map(q => {
      const choiceMap = {};
      for (const c of q.choices || []) choiceMap[String(c.choice_label).trim().toUpperCase()] = c.choice_text || '';
      return {
        question_id: q.question_id,
        number: numberOf(q, 0),
        question_text: q.question_text || '',
        correct_answer: q.correct_answer || 'A',
        explanation: q.explanation || '',
        choices: { A: choiceMap.A || '', B: choiceMap.B || '', C: choiceMap.C || '', D: choiceMap.D || '' },
      };
    });
    setEditingGroup({
      material_id: group.material_id,
      label: listeningGroupLabel(group, part),
      transcript: group.transcript || '',
      originalTranscript: group.transcript || '',
      questions: qs,
    });
  };
  const updateEditQuestion = (idx, patch) => {
    setEditingGroup(prev => prev ? {
      ...prev,
      questions: prev.questions.map((q, i) => i === idx ? { ...q, ...patch } : q),
    } : prev);
  };
  const updateEditChoice = (idx, label, text) => {
    setEditingGroup(prev => prev ? {
      ...prev,
      questions: prev.questions.map((q, i) => i === idx ? { ...q, choices: { ...q.choices, [label]: text } } : q),
    } : prev);
  };
  const saveEditGroup = async () => {
    if (!editingGroup) return;
    for (const q of editingGroup.questions) {
      if (!q.question_text.trim()) {
        message.warning(`Vui lòng nhập nội dung cho Câu ${q.number}.`);
        return;
      }
      if (['A', 'B', 'C', 'D'].some(lbl => !q.choices[lbl]?.trim())) {
        message.warning(`Vui lòng nhập đủ 4 đáp án A–D cho Câu ${q.number}.`);
        return;
      }
    }
    setEditSaving(true);
    try {
      if (editingGroup.material_id && editingGroup.transcript !== editingGroup.originalTranscript) {
        await listeningService.updateMaterial(editingGroup.material_id, {
          transcript: editingGroup.transcript.trim() || null,
        });
      }
      for (const q of editingGroup.questions) {
        await listeningService.updateQuestion(q.question_id, {
          question_text: q.question_text.trim(),
          correct_answer: q.correct_answer,
          explanation: q.explanation.trim() || null,
          choices: ['A', 'B', 'C', 'D'].map(label => ({ label, text: q.choices[label].trim() })),
        });
      }
      message.success('Đã cập nhật nhóm câu hỏi');
      setEditingGroup(null);
      onRefresh?.();
    } catch (e) {
      const errorMsg = e?.response?.data?.error || e?.message || 'Cập nhật nhóm câu hỏi thất bại';
      const code = e?.response?.data?.code;
      if (code === 'HAS_ATTEMPTS' || errorMsg.includes('đang được sử dụng trong đề thi') || errorMsg.includes('đã có lượt làm bài')) {
        Modal.error({ title: 'Không thể sửa nhóm', content: errorMsg, okText: 'Đã hiểu' });
      } else {
        message.error(errorMsg);
      }
    } finally {
      setEditSaving(false);
    }
  };
  useEffect(() => () => activeAudio.current?.pause(), []);
  useEffect(() => {
    setPage(1);
    setExpanded([]);
    activeAudio.current?.pause();
  }, [groups]);
  const query = search.trim().toLocaleLowerCase('vi');
  const filtered = groups.filter(group => [listeningGroupLabel(group, part), ...questionsOf(group).map(q => `${numberOf(q, 0)} ${q.question_text}`)].join(' ').toLocaleLowerCase('vi').includes(query));
  const toggle = group => {
    activeAudio.current?.pause();
    setExpanded(previous => previous.includes(keyOf(group)) ? [] : [keyOf(group)]);
  };
  const navigateGroup = index => {
    const group = filtered[index];
    if (!group) return;
    activeAudio.current?.pause();
    setExpanded([keyOf(group)]);
    requestAnimationFrame(() => mobileGroups.current.get(keyOf(group))?.scrollIntoView({ block: 'start', behavior: 'instant' }));
  };
  const play = event => {
    onPlay();
    if (activeAudio.current !== event.currentTarget) activeAudio.current?.pause();
    activeAudio.current = event.currentTarget;
  };
  useEffect(() => { activeAudio.current?.pause(); }, [mobile]);
  const renderDetail = group => {
        const questions = questionsOf(group);
        const images = [...new Set(questions.map(q => q.image_url).filter(Boolean))];
        return <div className="part3-list__detail">
          {images.length > 0 && <div className="part3-list__images">{images.map(url => <Image key={url} src={resolveMediaUrl(url)} alt={`Hình minh họa ${listeningGroupLabel(group, part)}`} />)}</div>}
          <div className="part3-list__questions">{questions.map((q, i) => <article className="part3-list__question" key={q.question_id}>
            <div className="part3-list__question-heading"><span>Câu {numberOf(q, i)}</span><span className="part3-list__key">Đáp án {q.correct_answer}</span></div>
            <p>{q.question_text}</p>
            <div className="part3-list__choices">{q.choices?.map(choice => <div key={choice.choice_label} className={`part3-list__choice${choice.choice_label === q.correct_answer ? ' is-correct' : ''}`}><strong>{choice.choice_label}</strong><span>{choice.choice_text}</span></div>)}</div>
            {q.explanation && <details className="part3-list__explanation"><summary>Lời giải & bản dịch</summary><div>{q.explanation}</div></details>}
          </article>)}</div>
          {group.transcript && <details className="part3-list__transcript"><summary>{part === 4 ? 'Nội dung bài nói' : 'Lời thoại hội thoại'}</summary><div>{group.transcript}</div></details>}
          <Modal title={editingGroup ? `Sửa ${editingGroup.label}` : 'Sửa nhóm câu hỏi'} open={!!editingGroup} width={760} onCancel={() => { if (!editSaving) setEditingGroup(null); }} onOk={saveEditGroup} confirmLoading={editSaving} okText="Lưu thay đổi" cancelText="Hủy">
      {editingGroup && <Space direction="vertical" style={{ width: '100%' }} size={14}>
        <div>
          <div style={{ fontWeight: 600, marginBottom: 6 }}>{part === 4 ? 'Nội dung bài nói (Transcript)' : 'Lời thoại hội thoại (Transcript)'}</div>
          <Input.TextArea rows={3} value={editingGroup.transcript} onChange={e => setEditingGroup(prev => prev ? { ...prev, transcript: e.target.value } : prev)} placeholder="Nhập lời thoại hoặc nội dung bài nói (tùy chọn)..." />
        </div>
        {editingGroup.questions.map((q, idx) => (
          <Card key={q.question_id} size="small" title={`Câu ${q.number}`}>
            <Space direction="vertical" style={{ width: '100%' }} size={8}>
              <Input.TextArea rows={2} value={q.question_text} onChange={e => updateEditQuestion(idx, { question_text: e.target.value })} placeholder="Nội dung câu hỏi" />
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
                {['A', 'B', 'C', 'D'].map(lbl => (
                  <Input key={lbl} addonBefore={lbl} value={q.choices[lbl]} onChange={e => updateEditChoice(idx, lbl, e.target.value)} placeholder={`Đáp án ${lbl}`} />
                ))}
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                <span style={{ fontWeight: 500 }}>Đáp án đúng:</span>
                <Select style={{ width: 130 }} value={q.correct_answer} onChange={v => updateEditQuestion(idx, { correct_answer: v })} options={['A', 'B', 'C', 'D'].map(v => ({ value: v, label: `Đáp án ${v}` }))} />
              </div>
              <Input.TextArea rows={2} value={q.explanation} onChange={e => updateEditQuestion(idx, { explanation: e.target.value })} placeholder="Lời giải & bản dịch (tùy chọn)" />
            </Space>
          </Card>
        ))}
      </Space>}
    </Modal>
  </div>;
  };
  const columns = [
    { title: part === 4 ? 'Nhóm câu hỏi' : title, key: 'title', render: (_, group) => <div className="part3-list__title"><Button type="link" onClick={() => toggle(group)}>{listeningGroupLabel(group, part)}</Button><span>{group.questions?.length || 0} câu{group.questions?.some(q => q.image_url) ? ' · Có hình minh họa' : ''}</span></div> },
    { title: 'Đáp án', key: 'answers', width: 200, render: (_, group) => <div className="part3-list__answers">{questionsOf(group).map((q, i) => <Tag key={q.question_id} color="green">{numberOf(q, i)}: {q.correct_answer}</Tag>)}</div> },
    { title: `Nghe ${noun}`, key: 'audio', width: 265, render: (_, group) => group.audio_url ? <audio className="part3-list__audio" controls preload="none" src={resolveMediaUrl(group.audio_url)} aria-label={`Audio ${listeningGroupLabel(group, part)}`} onPlay={play} /> : <Tag color="red">Thiếu audio</Tag> },
    { title: 'Thao tác', key: 'actions', width: 128, align: 'right', render: (_, group) => {
      const open = expanded.includes(keyOf(group));
      const locked = !!(group.test_id || group.questions?.some(q => q.test_id));
      return <Space size={2} wrap={false}>
        <Tooltip title={open ? 'Thu gọn' : 'Xem 3 câu hỏi'}><Button size="small" type="text" aria-label={open ? `Thu gọn ${noun}` : 'Xem câu hỏi'} aria-expanded={open} icon={open ? <UpOutlined /> : <DownOutlined />} onClick={() => toggle(group)} /></Tooltip>
        <Tooltip title={locked ? 'Nhóm có câu hỏi đang dùng trong đề thi' : `Sửa ${noun}`}><span><Button size="small" type="text" disabled={locked} aria-label={`Sửa ${noun}`} icon={<EditOutlined />} onClick={() => openEditGroup(group)} /></span></Tooltip>
        <Tooltip title={locked ? 'Nhóm có câu hỏi đang dùng trong đề thi' : `Xóa ${noun}`}><span><Button size="small" type="text" danger disabled={locked} aria-label={`Xóa ${noun}`} icon={<DeleteOutlined />} onClick={() => onDelete(group)} /></span></Tooltip>
      </Space>;
    } },
  ];
  return <div className="part3-list">
    <div className="part3-list__toolbar"><div className="part3-list__summary"><strong>{title} Part {part}</strong><span>{groups.length} {noun} · {groups.reduce((sum, g) => sum + (g.questions?.length || 0), 0)} câu hỏi</span></div><Input allowClear prefix={<SearchOutlined />} placeholder={`Tìm ${noun}, nội dung hoặc số câu`} aria-label={`Tìm câu hỏi Part ${part}`} value={search} onChange={event => { activeAudio.current?.pause(); setSearch(event.target.value); setPage(1); setExpanded([]); }} />{importButton}</div>
    {mobile ? <Spin spinning={loading}>
      <div className="part4-mobile" aria-label="Các nhóm câu hỏi Part 4">
        {!filtered.length && <Empty description={query ? 'Không tìm thấy bài nói phù hợp.' : 'Chưa có bài nói. Nhập Excel cùng audio và ảnh để bắt đầu.'} />}
        {filtered.map((group, index) => {
          const open = expanded.includes(keyOf(group));
          const locked = !!(group.test_id || group.questions?.some(q => q.test_id));
          const label = listeningGroupLabel(group, part);
          return <section className={`part4-mobile__group${open ? ' is-open' : ''}`} key={keyOf(group)} ref={node => { if (node) mobileGroups.current.set(keyOf(group), node); else mobileGroups.current.delete(keyOf(group)); }}>
            <div className="part4-mobile__player">
              <button className="part4-mobile__toggle" aria-expanded={open} aria-controls={`part4-group-${keyOf(group)}`} onClick={() => toggle(group)}>
                <span><strong>{label}</strong><small>{group.questions?.length || 0} câu hỏi{group.questions?.some(q => q.image_url) ? ' · Có hình minh họa' : ''}</small></span>
                {open ? <UpOutlined /> : <DownOutlined />}
              </button>
              {open && (group.audio_url ? <audio key={group.audio_url} controls preload="none" src={resolveMediaUrl(group.audio_url)} aria-label={`Audio ${label}`} onPlay={play} /> : <Tag color="red">Thiếu audio</Tag>)}
            </div>
            {open && <div id={`part4-group-${keyOf(group)}`} className="part4-mobile__body">
              {renderDetail(group)}
              <nav className="part4-mobile__navigation" aria-label="Chuyển nhóm câu hỏi">
                <Button icon={<LeftOutlined />} disabled={index === 0} onClick={() => navigateGroup(index - 1)}>Nhóm trước</Button>
                <Button disabled={index === filtered.length - 1} onClick={() => navigateGroup(index + 1)}>Nhóm tiếp <RightOutlined /></Button>
              </nav>
              <div className="part4-mobile__footer">
                <span>Nhóm {index + 1}/{filtered.length}</span>
                <Space size={4}>
                  <Tooltip title={locked ? 'Nhóm có câu hỏi đang dùng trong đề thi' : 'Sửa nhóm câu hỏi'}><Button type="text" disabled={locked} icon={<EditOutlined />} onClick={() => openEditGroup(group)}>Sửa</Button></Tooltip>
                  <Tooltip title={locked ? 'Nhóm có câu hỏi đang dùng trong đề thi' : 'Xóa nhóm câu hỏi'}><Button type="text" danger disabled={locked} icon={<DeleteOutlined />} onClick={() => onDelete(group)}>Xóa nhóm</Button></Tooltip>
                </Space>
              </div>
            </div>}
          </section>;
        })}
      </div>
    </Spin> : <Table size="small" rowKey={keyOf} columns={columns} dataSource={filtered} loading={loading} scroll={{ x: 830 }}
      pagination={{ current: page, pageSize, pageSizeOptions: [10, 20, 50], onChange: (value, nextSize) => { setPage(nextSize === pageSize ? value : 1); setPageSize(nextSize); setExpanded([]); activeAudio.current?.pause(); }, showSizeChanger: true, hideOnSinglePage: false, locale: { items_per_page: '/ trang' }, showTotal: total => `${total} ${noun}` }}
      locale={{ emptyText: query ? `Không tìm thấy ${noun} phù hợp.` : `Chưa có ${noun}. Nhập Excel cùng audio và ảnh để bắt đầu.` }}
      expandable={{ showExpandColumn: false, expandedRowKeys: expanded, expandedRowRender: renderDetail }} />}
    <Modal title={editingGroup ? `Sửa ${editingGroup.label}` : 'Sửa nhóm câu hỏi'} open={!!editingGroup} width={760} onCancel={() => { if (!editSaving) setEditingGroup(null); }} onOk={saveEditGroup} confirmLoading={editSaving} okText="Lưu thay đổi" cancelText="Hủy">
      {editingGroup && <Space direction="vertical" style={{ width: '100%' }} size={14}>
        <div>
          <div style={{ fontWeight: 600, marginBottom: 6 }}>{part === 4 ? 'Nội dung bài nói (Transcript)' : 'Lời thoại hội thoại (Transcript)'}</div>
          <Input.TextArea rows={3} value={editingGroup.transcript} onChange={e => setEditingGroup(prev => prev ? { ...prev, transcript: e.target.value } : prev)} placeholder="Nhập lời thoại hoặc nội dung bài nói (tùy chọn)..." />
        </div>
        {editingGroup.questions.map((q, idx) => (
          <Card key={q.question_id} size="small" title={`Câu ${q.number}`}>
            <Space direction="vertical" style={{ width: '100%' }} size={8}>
              <Input.TextArea rows={2} value={q.question_text} onChange={e => updateEditQuestion(idx, { question_text: e.target.value })} placeholder="Nội dung câu hỏi" />
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
                {['A', 'B', 'C', 'D'].map(lbl => (
                  <Input key={lbl} addonBefore={lbl} value={q.choices[lbl]} onChange={e => updateEditChoice(idx, lbl, e.target.value)} placeholder={`Đáp án ${lbl}`} />
                ))}
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                <span style={{ fontWeight: 500 }}>Đáp án đúng:</span>
                <Select style={{ width: 130 }} value={q.correct_answer} onChange={v => updateEditQuestion(idx, { correct_answer: v })} options={['A', 'B', 'C', 'D'].map(v => ({ value: v, label: `Đáp án ${v}` }))} />
              </div>
              <Input.TextArea rows={2} value={q.explanation} onChange={e => updateEditQuestion(idx, { explanation: e.target.value })} placeholder="Lời giải & bản dịch (tùy chọn)" />
            </Space>
          </Card>
        ))}
      </Space>}
    </Modal>
  </div>;
}
