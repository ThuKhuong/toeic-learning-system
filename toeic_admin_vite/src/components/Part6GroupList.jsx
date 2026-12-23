// Bảng nhóm Part 6 với đoạn văn, đáp án và phần chi tiết có thể mở rộng.
import { useState } from 'react';
import { Button, Collapse, Image, Space, Spin, Table, Tag, Tooltip } from 'antd';
import { EyeOutlined, EyeInvisibleOutlined, EditOutlined, DeleteOutlined } from '@ant-design/icons';
import './Part6GroupList.css';

const numberOf = (question, index) => question.source_question_number || question.order_in_test || Number(String(question.question_text || '').match(/^\s*(\d+)\.?\s*$/)?.[1]) || index + 1;
const questionsOf = group => [...group.questions].sort((a,b) => numberOf(a,0) - numberOf(b,0));
const keyOf = group => group.group_id || group.passage_id || group.questions[0]?.id;

export default function Part6GroupList({ groups, loading, details, loadingChoices, resolveImg, onLoadDetails, onEdit, onDelete }) {
  const [expanded, setExpanded] = useState([]);
  // Mở hoặc thu gọn nhóm, tải lựa chọn từ trang cha khi mở.
  const toggle = group => {
    const key = keyOf(group);
    if (expanded.includes(key)) setExpanded(previous => previous.filter(value => value !== key));
    else { setExpanded(previous => [...previous,key]); onLoadDetails(group).catch(() => {}); }
  };
  // Các cột thông tin và nút thao tác của bảng quản trị.
  const columns = [
    {title:'Nhóm câu hỏi',key:'group',width:210,render:(_,group)=>{
      const questions=questionsOf(group);
      return <div><strong>Câu {numberOf(questions[0],0)}–{numberOf(questions.at(-1),questions.length-1)}</strong><div className="part6-list__source">{group.source_set || 'Chưa phân bộ'}</div><span className="part6-list__muted">{questions.length} câu hỏi</span></div>;
    }},
    {title:'Đoạn văn',key:'passage',width:180,render:(_,group)=>group.passage_image_url ? <Image src={resolveImg(group.passage_image_url)} alt={group.passage_title || 'Đoạn văn Part 6'} width={144} height={82} style={{objectFit:'contain',background:'#f7f9fa',borderRadius:6}} /> : <div className="part6-list__excerpt">{group.passage_content || 'Chưa có đoạn văn'}</div>},
    {title:'Đáp án đúng',key:'answers',width:230,render:(_,group)=><div className="part6-list__keys">{questionsOf(group).map((question,index)=><Tag key={question.id} color="green">{numberOf(question,index)}: {question.correct_answer || '—'}</Tag>)}</div>},
    {title:'Đề luyện thi',key:'test',width:160,render:(_,group)=>group.test_name ? <Tag color="blue">{group.test_name}</Tag> : <span className="part6-list__muted">Chưa gán</span>},
    {title:'Thao tác',key:'actions',width:130,align:'center',render:(_,group)=>{
      const locked=group.test_id || group.questions.some(question=>question.test_id);
      const isExpanded=expanded.includes(keyOf(group));
      return <Space size={4}>
        <Tooltip title={isExpanded?'Thu gọn':'Xem chi tiết'}><Button type="text" size="small" aria-label={isExpanded?'Thu gọn':'Xem chi tiết'} aria-expanded={isExpanded} icon={isExpanded?<EyeInvisibleOutlined />:<EyeOutlined />} onClick={()=>toggle(group)} /></Tooltip>
        <Tooltip title={locked?'Nhóm đang được dùng trong đề luyện thi':'Sửa nhóm'}><span><Button type="text" size="small" aria-label="Sửa nhóm" icon={<EditOutlined />} disabled={!!locked} onClick={async()=>{try{await onLoadDetails(group);onEdit(group);}catch{/* Loader displays the error. */}}} /></span></Tooltip>
        <Tooltip title="Xóa nhóm"><Button type="text" size="small" danger aria-label="Xóa nhóm" icon={<DeleteOutlined />} onClick={event=>onDelete(group,event)} /></Tooltip>
      </Space>;
    }},
  ];
  return <div className="part6-list">
    <div className="part6-list__heading"><strong>Danh sách đoạn văn Part 6</strong><span className="part6-list__muted">{groups.length} nhóm · {groups.reduce((sum,group)=>sum+group.questions.length,0)} câu</span></div>
    <Table size="small" rowKey={keyOf} columns={columns} dataSource={groups} loading={loading} scroll={{x:910}}
      pagination={{pageSize:5,showSizeChanger:false,hideOnSinglePage:true,showTotal:total=>`${total} nhóm đoạn văn`}}
      locale={{emptyText:'Chưa có nhóm câu hỏi phù hợp.'}}
      expandable={{showExpandColumn:false,expandedRowKeys:expanded,onExpandedRowsChange:setExpanded,expandedRowRender:group=><div className="part6-list__detail">
        <section className="part6-list__passage"><h3>Đoạn văn</h3>{group.passage_image_url && <Image src={resolveImg(group.passage_image_url)} alt="Đoạn văn Part 6" style={{width:'100%',maxHeight:480,objectFit:'contain'}} />}{group.passage_content && <div className="part6-list__text">{group.passage_content}</div>}</section>
        <section className="part6-list__questions">{questionsOf(group).map((question,index)=>{
          const data=details[question.id];
          const text=String(question.question_text || '').trim();
          return <article className="part6-list__question" key={question.id}>
            <div className="part6-list__question-heading"><strong>Câu {numberOf(question,index)}</strong><Tag color="green">Đáp án {question.correct_answer}</Tag></div>
            {text && !/^\d+\.?$/.test(text) && <p>{text}</p>}
            {loadingChoices[question.id] ? <Spin size="small" /> : data?.choices?.length ? <div className="reading-answer-grid">{data.choices.map(choice=><div className={`reading-answer${choice.choice_label===question.correct_answer?' is-correct':''}`} key={choice.choice_label}><span className="reading-answer-label">{choice.choice_label}</span><span>{choice.choice_text}</span></div>)}</div> : <Button size="small" onClick={()=>onLoadDetails(group).catch(()=>{})}>Tải lại lựa chọn</Button>}
            {data?.explanation && <Collapse ghost size="small" items={[{key:'explanation',label:'Lời giải & bản dịch',children:<div className="part6-list__text">{data.explanation}</div>}]} />}
          </article>;
        })}</section>
      </div>}} />
  </div>;
}
