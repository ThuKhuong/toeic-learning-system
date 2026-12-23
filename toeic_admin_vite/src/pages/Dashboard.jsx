import { useEffect, useState } from 'react';
import { Alert, Button, Skeleton, Statistic, Table, Tag } from 'antd';
import { ArrowRightOutlined, ReloadOutlined } from '@ant-design/icons';
import { useNavigate } from 'react-router-dom';
import { adminService } from '../services';

export default function Dashboard() {
  const navigate = useNavigate();
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  async function refresh() {
    setLoading(true);
    setError('');
    try {
      setData(await adminService.getDashboardStats());
    } catch {
      setError('Không tải được thống kê. Vui lòng thử lại.');
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    refresh();
  }, []);

  const metrics = [
    ['Người học', data?.stats?.students, '/users'],
    ['Đề luyện thi', data?.stats?.tests, '/tests'],
    ['Câu hỏi', data?.stats?.questions, '/questions'],
  ];

  const resources = [
    ['Listening', 'Part 1–4', '/listening'],
    ['Reading', 'Part 5–7', '/questions'],
    ['Đề luyện thi', 'Part 1–7', '/tests'],
    ['Từ vựng', 'Hệ thống', '/vocabulary'],
    ['Báo cáo học tập', '7 Part', '/learning-assessment'],
  ];

  return (
    <div className="dashboard">
      {error && (
        <Alert
          type="error"
          message={error}
          showIcon
          action={<Button size="small" onClick={refresh}>Thử lại</Button>}
        />
      )}
      <div className="section-toolbar">
        <span className="muted">Số liệu hệ thống</span>
        <Button size="small" icon={<ReloadOutlined />} loading={loading} onClick={refresh}>
          Làm mới
        </Button>
      </div>
      <div className="overview-metrics">
        {metrics.map(([title, value, route]) => (
          <div className="overview-metric" key={title}>
            <div>
              <div className="overview-metric-label">{title}</div>
              {loading ? <Skeleton.Input active size="small" /> : <Statistic value={error ? '—' : value ?? '—'} />}
            </div>
            <button className="metric-link" onClick={() => navigate(route)}>
              Quản lý <ArrowRightOutlined />
            </button>
          </div>
        ))}
      </div>
      <div className="overview-columns">
        <section className="activity-panel" aria-label="Hoạt động học tập">
          <div className="section-toolbar">
            <h2>Hoạt động gần đây</h2>
            <Button type="link" size="small" onClick={() => navigate('/test-attempts')}>
              Tất cả lượt làm <ArrowRightOutlined />
            </Button>
          </div>
          <div className="today-summary">
            <div className="today-metric">
              <span>Người học hôm nay:</span>
              <strong>{loading || error ? '—' : data?.quickStats?.activeToday ?? '—'}</strong>
            </div>
            <div className="today-metric">
              <span>Bài nộp hôm nay:</span>
              <strong>{loading || error ? '—' : data?.quickStats?.testsCompletedToday ?? '—'}</strong>
            </div>
          </div>
          <Table
            loading={loading}
            rowKey="key"
            size="small"
            pagination={false}
            scroll={{ x: 480 }}
            dataSource={error ? [] : data?.recentActivity ?? []}
            locale={{ emptyText: error ? 'Chưa tải được hoạt động' : 'Chưa có lượt thi hoàn tất' }}
            columns={[
              { title: 'Nội dung', dataIndex: 'action' },
              { title: 'Người học', dataIndex: 'user' },
              { title: 'Thời gian', dataIndex: 'time', width: 120 },
            ]}
          />
        </section>
        <section aria-label="Quản lý nội dung">
          <div className="resource-list">
            <div className="section-toolbar" style={{ padding: '12px 16px', margin: 0, borderBottom: '1px solid var(--ui-line)' }}>
              <h2>Danh mục truy cập nhanh</h2>
            </div>
            {resources.map(([title, tag, route]) => (
              <button key={title} className="resource-card" onClick={() => navigate(route)}>
                <div className="resource-card-main">
                  <strong>{title}</strong>
                  <Tag>{tag}</Tag>
                </div>
                <ArrowRightOutlined />
              </button>
            ))}
          </div>
        </section>
      </div>
    </div>
  );
}
