import { useEffect, useRef, useState } from 'react';
import { Alert, Button, Card, Col, Empty, Row, Select, Space, Spin, Statistic, Table, Tabs, Tag, Typography } from 'antd';
import api from '../services/api';
import { createLiveReportStore } from './liveReportStore';
import './style.css';

const { Text } = Typography;
const percent = x => (!Number.isFinite(x) ? '—' : `${(x * 100).toFixed(1)}%`);
const date = x => (x ? new Date(x).toLocaleString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh' }) : 'Chưa có');

const historyColumns = [
  { title: 'Lượt', dataIndex: 'attempt_id', render: id => <Text strong>#{id}</Text>, width: 85 },
  { title: 'Thời gian nộp', dataIndex: 'end_time', render: date, width: 185 },
  {
    title: 'Kết quả',
    render: (_, r) => (
      r.answered > 0 ? (
        <div className="report-cell-lines">
          <span>Đúng {r.correct} / {r.answered} câu</span>
          <Text type="secondary">Sai {r.incorrect} câu</Text>
        </div>
      ) : (
        <Text type="secondary">Chưa trả lời</Text>
      )
    ),
  },
  {
    title: 'Tỷ lệ đúng',
    width: 115,
    render: (_, r) => (
      r.answered > 0 ? <Text strong>{percent(r.correct / r.answered)}</Text> : <Text type="secondary">—</Text>
    ),
  },
  {
    title: 'Bỏ trống',
    dataIndex: 'unanswered',
    width: 105,
    render: n => `${n} câu`,
  },
];

const accuracyColor = rate => {
  if (!Number.isFinite(rate)) return '#cbd5e1';
  if (rate >= 0.75) return '#15803d';
  if (rate >= 0.5) return '#0f766e';
  return '#b45309';
};

const columns = [
  {
    title: 'Phần thi', dataIndex: 'part', width: 120,
    render: (n, r) => (
      <div className="report-part">
        <Text strong>Part {n}</Text>
        <Text type="secondary">{r.attempt_count > 0 ? `${r.attempt_count} lượt làm` : 'Chưa làm'}</Text>
      </div>
    ),
  },
  {
    title: 'Kết quả', width: 220,
    render: (_, r) => (
      r.answered > 0 ? (
        <div className="report-cell-lines">
          <Text strong>Đúng {r.correct} / {r.answered} câu</Text>
          <Text type="secondary">Sai {r.incorrect} câu</Text>
        </div>
      ) : (
        <Text type="secondary">Chưa trả lời</Text>
      )
    ),
  },
  {
    title: 'Tỷ lệ đúng', width: 180,
    render: (_, r) => (
      r.answered > 0 ? (
        <div className="report-result">
          <Text strong>{percent(r.accuracy)}</Text>
          <div className="report-result-meter" aria-hidden="true">
            <span style={{
              width: `${Number.isFinite(r.accuracy) ? Math.min(100, Math.max(0, r.accuracy * 100)) : 0}%`,
              backgroundColor: accuracyColor(r.accuracy),
            }} />
          </div>
        </div>
      ) : (
        <Text type="secondary">—</Text>
      )
    ),
  },
  {
    title: 'Câu bỏ trống', dataIndex: 'unanswered', width: 120,
    render: (n, r) => (r.attempt_count > 0 ? `${n} câu` : <Text type="secondary">—</Text>),
  },
];

function PartDetails({ row }) {
  const history = [...(row.history_points || [])].reverse();
  return (
    <div className="report-part-details" data-testid={`history-part-${row.part}`}>
      <div className="report-history-title">Lịch sử các lượt làm ({history.length} lượt)</div>
      <Table
        rowKey="attempt_id"
        size="small"
        pagination={false}
        dataSource={history}
        columns={historyColumns}
        scroll={{ x: 560 }}
      />
    </div>
  );
}

function AiReport({ report }) {
  const ranking = report.ai_ranking;
  return (
    <div className="report-ai-section">
      <Card
        size="small"
        title="Dự đoán khả năng làm bài theo Part"
        extra={(ranking?.strongest_part || ranking?.weakest_part) && (
          <Space wrap size={6}>
            {ranking.weakest_part && <Tag color="orange">Ưu tiên ôn: Part {ranking.weakest_part}</Tag>}
            {ranking.strongest_part && <Tag color="green">Tốt nhất: Part {ranking.strongest_part}</Tag>}
          </Space>
        )}
        data-testid="ai-predictions"
      >
        <Table rowKey="part" size="small" pagination={false} dataSource={report.parts} scroll={{ x: 520 }} columns={[
          { title: 'Phần thi', dataIndex: 'part', width: 110, render: n => <Text strong>Part {n}</Text> },
          {
            title: 'Khả năng đúng lượt tới',
            width: 210,
            render: (_, r) => {
              const prob = r.ai?.v2_estimate?.probability;
              if (!Number.isFinite(prob)) return <Text type="secondary">—</Text>;
              return (
                <div className="report-result">
                  <strong className="report-ai-probability">{percent(prob)}</strong>
                  <div className="report-result-meter" aria-hidden="true">
                    <span style={{
                      width: `${Math.min(100, Math.max(0, prob * 100))}%`,
                      backgroundColor: '#1d4ed8',
                    }} />
                  </div>
                </div>
              );
            },
          },
          {
            title: 'Đánh giá',
            render: (_, r) => {
              const estimate = r.ai?.v2_estimate;
              if (Number.isFinite(estimate?.probability)) {
                return (
                  <Tag color={estimate.ability_level === 'good' ? 'green' : estimate.ability_level === 'needs_improvement' ? 'orange' : 'blue'}>
                    {estimate.ability_label || 'Đã có dự đoán'}
                  </Tag>
                );
              }
              return (
                <Text type="secondary">
                  {!r.answered
                    ? 'Chưa có bài làm'
                    : r.first_answers < 10
                      ? `Cần thêm bài làm (${r.first_answers}/10 câu)`
                      : 'Chưa đủ dữ liệu'}
                </Text>
              );
            },
          },
        ]} />
      </Card>

      <Card size="small" title="Gợi ý luyện tập tiếp theo" data-testid="part-recommendations">
        {(report.recommendations || []).length ? (
          <div className="report-recommendations">
            {report.recommendations.map(step => (
              <div className="report-recommendation" key={`${step.part}-${step.action}`}>
                <Tag color={step.action === 'review_part' ? 'orange' : 'blue'}>Part {step.part}</Tag>
                <div>
                  <Text strong>{step.title}</Text>
                  {step.reason && <div className="report-recommendation-reason">{step.reason}</div>}
                </div>
              </div>
            ))}
          </div>
        ) : (
          <Text type="secondary">Chưa có gợi ý. Hoàn thành thêm bài luyện để AI phân tích.</Text>
        )}
      </Card>
    </div>
  );
}

export default function LiveAssessmentApp() {
  const [state, setState] = useState({ learners: [], selected: null, report: null, busy: true, error: '' });
  const store = useRef(null);

  useEffect(() => {
    const live = createLiveReportStore({
      request: (path, signal) => api.get(`/admin/learning-reports${path}`, { signal, timeout: 8000 }),
      onState: setState,
      getSession: () => localStorage.getItem('adminToken') || sessionStorage.getItem('adminToken') || '',
      visible: () => document.visibilityState !== 'hidden',
      subscribe: callback => {
        document.addEventListener('visibilitychange', callback);
        window.addEventListener('focus', callback);
        window.addEventListener('storage', callback);
        return () => {
          document.removeEventListener('visibilitychange', callback);
          window.removeEventListener('focus', callback);
          window.removeEventListener('storage', callback);
        };
      },
    });
    store.current = live;
    live.start();
    return () => {
      live.stop();
      store.current = null;
    };
  }, []);

  const { learners, selected, report, busy, error } = state;

  return (
    <main className="assessment-page live-assessment">
      <Card size="small" className="report-identity" data-testid="report-identity">
        <div className="report-toolbar">
          <div className="report-identity-content">
              <Text strong className="report-learner-name">
                {report ? report.learner.full_name || `Học viên #${report.learner.user_id}` : 'Hồ sơ học viên'}
              </Text>
              {report && (
                <div className="report-dates">
                  <span>Mốc dữ liệu cập nhật: {date(report.source.as_of)}</span>
                  <span>Bài gần nhất: {date(report.source.last_completed_at)}</span>
                </div>
              )}
          </div>
          <div className="report-toolbar-actions">
              <Select
                aria-label="Chọn người học"
                className="report-learner-select"
                showSearch
                optionFilterProp="label"
                value={selected}
                onChange={id => store.current?.select(id)}
                options={learners.map(u => ({ value: u.user_id, label: u.full_name || `Học viên #${u.user_id}` }))}
              />
              <Button onClick={() => store.current?.reload()} loading={busy}>
                Tải lại
              </Button>
          </div>
        </div>
      </Card>

      {error && (
        <Alert
          data-testid="report-error"
          type="error"
          showIcon
          message="Không tải được báo cáo"
          description={`${error} Kiểm tra kết nối Backend cổng 3000 và quyền quản trị.`}
        />
      )}

      {!report ? (
        busy ? (
          <div className="report-loading"><Spin aria-label="Đang tải báo cáo" /></div>
        ) : (
          <Empty description={error ? 'Chưa tải được báo cáo' : 'Chưa có người học'} />
        )
      ) : (
        <>
          <Row gutter={[12, 12]} className="assessment-counts" data-testid="report-totals">
            <Col xs={12} md={6}>
              <Card size="small"><Statistic title="Lượt làm bài đã nộp" value={report.total.attempt_count} /></Card>
            </Col>
            <Col xs={12} md={6}>
              <Card size="small"><Statistic title="Câu đã trả lời" value={report.total.answered} /></Card>
            </Col>
            <Col xs={12} md={6}>
              <Card size="small">
                <Statistic
                  title="Trả lời đúng"
                  value={report.total.correct}
                />
                <div className="report-stat-note">
                  {report.total.answered > 0 ? `Tỷ lệ đúng: ${percent(report.total.correct / report.total.answered)} · ` : ''}
                  Sai: {report.total.incorrect} câu
                </div>
              </Card>
            </Col>
            <Col xs={12} md={6}>
              <Card size="small">
                <Statistic title="Câu bỏ trống" value={report.total.unanswered} />
              </Card>
            </Col>
          </Row>

          <Tabs className="report-tabs" defaultActiveKey="history" items={[
            {
              key: 'history', label: 'Kết quả đã làm',
              children: (
                <Card size="small" title="Kết quả theo Part" data-testid="parts-table">
                  <Table className="report-parts-table" rowKey="part" size="small" pagination={false} dataSource={report.parts} columns={columns} scroll={{ x: 640 }} expandable={{
                    columnWidth: 85,
                    rowExpandable: row => !!row.history_points?.length,
                    expandIcon: ({ expanded, onExpand, record, expandable }) => expandable ? <Button type="link" size="small" aria-label={`${expanded ? 'Thu gọn' : 'Xem chi tiết'} Part ${record.part}`} aria-expanded={expanded} onClick={event => onExpand(record, event)}>{expanded ? 'Thu gọn' : 'Chi tiết'}</Button> : null,
                    expandedRowRender: row => <PartDetails row={row} />,
                  }} />
                </Card>
              ),
            },
            { key: 'ai', label: 'AI dự đoán', children: <AiReport report={report} /> },
          ]} />
        </>
      )}
    </main>
  );
}
