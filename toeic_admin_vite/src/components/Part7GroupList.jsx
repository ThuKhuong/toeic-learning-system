// Hiển thị nhóm Part 7; thao tác sửa, xóa được chuyển về trang Questions.
import { useState } from 'react';
import { Button, Empty, Grid, Image, Pagination, Space, Spin, Table, Tag, Tooltip } from 'antd';
import { DeleteOutlined, EditOutlined, DownOutlined, UpOutlined } from '@ant-design/icons';
import './Part7GroupList.css';

const numberOf = (q, index) => q.source_question_number || q.order_in_test || index + 1;
const questionsOf = g => [...g.questions].sort((a,b) => numberOf(a,0) - numberOf(b,0));
const keyOf = g => g.group_id || g.passage_id || g.questions[0]?.id;
const labelOf = g => {
  const questions = questionsOf(g);
  return `Câu ${numberOf(questions[0],0)}–${numberOf(questions.at(-1),questions.length-1)}`;
};
const passagesOf = g => g.passages?.length ? [...g.passages].sort((a,b)=>(a.position || 0)-(b.position || 0)) : [{image_url:g.passage_image_url,content:g.passage_content,translation:g.questions[0]?.passage_translation,explanation:g.questions[0]?.passage_explanation}];

export default function Part7GroupList({ groups, loading, details, loadingChoices, resolveImg, onLoadDetails, onEdit, onDelete }) {
  const [expanded, setExpanded] = useState(null);
  const [page, setPage] = useState(1);
  const screens = Grid.useBreakpoint();
  const mobile = screens.md === false;
  // Mở một nhóm và nhờ trang cha tải lựa chọn, lời giải khi cần.
  const toggle = group => {
    const key = keyOf(group);
    setExpanded(expanded === key ? null : key);
    if (expanded !== key) onLoadDetails(group).catch(() => {});
  };
  // Nhóm đã dùng trong đề được khóa nút sửa trên giao diện.
  const actions = group => {
    const locked = !!(group.test_id || group.questions.some(q=>q.test_id));
    const open = expanded === keyOf(group);
    return <Space size={2}>
      <Tooltip title={open ? 'Thu gọn' : 'Xem đoạn văn và câu hỏi'}><Button type="text" size="small" aria-label={open ? `Thu gọn ${labelOf(group)}` : `Xem ${labelOf(group)}`} aria-expanded={open} icon={open ? <UpOutlined /> : <DownOutlined />} onClick={()=>toggle(group)} /></Tooltip>
      <Tooltip title={locked ? 'Nhóm đang dùng trong đề luyện thi' : 'Sửa nhóm'}><span><Button type="text" size="small" aria-label={`Sửa ${labelOf(group)}`} icon={<EditOutlined />} disabled={locked} onClick={async()=>{try{await onLoadDetails(group);onEdit(group);}catch{/* Loader reports errors. */}}} /></span></Tooltip>
      <Tooltip title="Xóa nhóm"><Button type="text" size="small" danger aria-label={`Xóa ${labelOf(group)}`} icon={<DeleteOutlined />} onClick={event=>onDelete(group,event)} /></Tooltip>
    </Space>;
  };
  const answerKeys = group => <div className="part7-list__keys">{questionsOf(group).map((q,i)=><Tag color="green" key={q.id}>{numberOf(q,i)}: {q.correct_answer || '—'}</Tag>)}</div>;
  const summary = group => <div className="part7-list__summary"><button className="part7-list__label" aria-expanded={expanded===keyOf(group)} onClick={()=>toggle(group)}>{labelOf(group)}</button><span>{group.questions.length} câu · {passagesOf(group).length} đoạn văn</span><span>{group.source_set || 'Chưa phân bộ'}</span></div>;
  // Dựng phần đoạn văn, bản dịch và các câu hỏi trong nhóm đang mở.
  const detail = group => {
    const passages = passagesOf(group);
    return <div className="part7-list__detail">
      <section className="part7-list__passages" aria-label={`Đoạn văn ${labelOf(group)}`}>
        <Image.PreviewGroup>{passages.map((passage,index)=><article key={passage.passage_id || index} className="part7-list__passage">
          <div className="part7-list__section-heading"><strong>Đoạn văn {passages.length>1 ? index+1 : ''}</strong>{passage.image_url && <span>Bấm ảnh để phóng to</span>}</div>
          {passage.image_url && <Image src={resolveImg(passage.image_url)} alt={`Đoạn văn ${index+1} · ${labelOf(group)}`} />}
          {passage.content && <div className="part7-list__text">{passage.content}</div>}
          {(passage.translation || passage.explanation) && <details className="part7-list__review"><summary>Bản dịch & giải thích đoạn văn</summary>{passage.translation && <div><strong>Bản dịch</strong><div className="part7-list__text">{passage.translation}</div></div>}{passage.explanation && <div><strong>Giải thích đoạn văn</strong><div className="part7-list__text">{passage.explanation}</div></div>}</details>}
        </article>)}</Image.PreviewGroup>
      </section>
      <section className="part7-list__questions" aria-label={`Câu hỏi ${labelOf(group)}`}>
        {questionsOf(group).map((q,index)=>{
          const data=details[q.id], answer=data?.correct_answer || q.correct_answer;
          return <article key={q.id} className="part7-list__question">
            <div className="part7-list__question-heading"><strong>Câu {numberOf(q,index)}</strong><Tag color="green">Đáp án {answer || '—'}</Tag></div>
            <p>{q.question_text}</p>
            {loadingChoices[q.id] ? <Spin size="small" /> : data?.choices?.length ? <div className="part7-list__choices">{data.choices.map(choice=><div key={choice.choice_label} className={`part7-list__choice${choice.choice_label===answer?' is-correct':''}`}><strong>{choice.choice_label}</strong><span>{choice.choice_text}</span></div>)}</div> : <Button size="small" onClick={()=>onLoadDetails(group).catch(()=>{})}>Tải lại lựa chọn</Button>}
            {(data?.explanation || q.explanation) && <details className="part7-list__review"><summary>Lời giải & bản dịch câu hỏi</summary><div className="part7-list__text">{data?.explanation || q.explanation}</div></details>}
          </article>;
        })}
      </section>
    </div>;
  };
  const columns = [
    {title:'Nhóm câu hỏi',key:'group',width:210,render:(_,g)=>summary(g)},
    {title:'Đoạn văn',key:'passages',width:130,render:(_,g)=>{
      const image=passagesOf(g).find(p=>p.image_url);
      return image ? <Image width={96} height={60} className="part7-list__thumbnail" src={resolveImg(image.image_url)} alt={`Ảnh nhỏ ${labelOf(g)}`} /> : <span className="part7-list__muted">Văn bản</span>;
    }},
    {title:'Đáp án đúng',key:'answers',render:(_,g)=>answerKeys(g)},
    {title:'Đề luyện thi',key:'test',width:150,render:(_,g)=>g.test_name?<Tag color="blue">{g.test_name}</Tag>:<span className="part7-list__muted">Chưa gán</span>},
    {title:'Thao tác',key:'actions',align:'right',width:120,render:(_,g)=>actions(g)},
  ];
  return <div className="part7-list">
    <div className="part7-list__heading"><strong>Đoạn văn Part 7</strong><span>{groups.length} nhóm · {groups.reduce((sum,g)=>sum+g.questions.length,0)} câu hỏi</span></div>
    {mobile ? <Spin spinning={loading}><div className="part7-list__mobile">
      {!groups.length && <Empty description="Chưa có nhóm câu hỏi phù hợp." />}
      {groups.slice((page-1)*10,page*10).map(g=><article key={keyOf(g)} className="part7-list__mobile-group"><div className="part7-list__mobile-heading">{summary(g)}{actions(g)}</div>{answerKeys(g)}{expanded===keyOf(g) && detail(g)}</article>)}
      <Pagination simple hideOnSinglePage current={page} pageSize={10} total={groups.length} onChange={value=>{setPage(value);setExpanded(null);}} />
    </div></Spin> : <Table size="small" rowKey={keyOf} columns={columns} dataSource={groups} loading={loading} scroll={{x:850}}
      locale={{emptyText:'Chưa có nhóm câu hỏi phù hợp.'}}
      pagination={{current:page,pageSize:10,showSizeChanger:false,hideOnSinglePage:true,showTotal:total=>`${total} nhóm đoạn văn`,onChange:value=>{setPage(value);setExpanded(null);}}}
      expandable={{showExpandColumn:false,expandedRowKeys:expanded===null?[]:[expanded],expandedRowRender:detail}} />}
  </div>;
}
