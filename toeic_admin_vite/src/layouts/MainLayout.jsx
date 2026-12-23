import { useState } from 'react';
import { MenuFoldOutlined, MenuUnfoldOutlined, DashboardOutlined, FileTextOutlined, LogoutOutlined, UserOutlined, SoundOutlined, CheckCircleOutlined, ReadOutlined, BookOutlined, DownOutlined } from '@ant-design/icons';
import { Layout, Menu, Button, Avatar, Dropdown, Drawer, Grid } from 'antd';
import { Outlet, useNavigate, useLocation } from 'react-router-dom';

const { Header, Sider, Content } = Layout;

const pages = {
  '/': 'Tổng quan hệ thống',
  '/learning-assessment': 'Báo cáo học tập',
  '/users': 'Quản lý người dùng',
  '/tests': 'Quản lý đề luyện thi',
  '/test-attempts': 'Kết quả làm bài',
  '/listening': 'Ngân hàng Listening',
  '/questions': 'Ngân hàng Reading',
  '/vocabulary': 'Kho từ vựng hệ thống',
};

const groups = [
  {
    type: 'group',
    label: 'Quản lý',
    children: [
      { key: '/', icon: <DashboardOutlined />, label: 'Tổng quan' },
      { key: '/learning-assessment', icon: <ReadOutlined />, label: 'Báo cáo học tập' },
      { key: '/users', icon: <UserOutlined />, label: 'Người dùng' },
      { key: '/test-attempts', icon: <CheckCircleOutlined />, label: 'Kết quả làm bài' },
    ],
  },
  {
    type: 'group',
    label: 'Học liệu TOEIC',
    children: [
      { key: '/tests', icon: <FileTextOutlined />, label: 'Đề luyện thi' },
      { key: '/listening', icon: <SoundOutlined />, label: 'Listening' },
      { key: '/questions', icon: <ReadOutlined />, label: 'Reading' },
      { key: '/vocabulary', icon: <BookOutlined />, label: 'Từ vựng' },
    ],
  },
];

function storedUser() {
  try {
    return JSON.parse(localStorage.getItem('adminUser') || sessionStorage.getItem('adminUser') || '{}');
  } catch {
    return {};
  }
}

export default function MainLayout() {
  const [collapsed, setCollapsed] = useState(false);
  const [mobileOpen, setMobileOpen] = useState(false);
  const screens = Grid.useBreakpoint();
  const mobile = !screens.lg;
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const pageTitle = pages[pathname] || pages['/'];
  const user = storedUser();
  const name = user.full_name || 'Quản trị viên';

  const logout = () => {
    for (const storage of [localStorage, sessionStorage]) {
      storage.removeItem('adminToken');
      storage.removeItem('adminUser');
    }
    navigate('/login', { replace: true });
  };

  const sidebar = (compact = false) => (
    <div className="sidebar-inner">
      <a
        className="admin-brand"
        href="/"
        onClick={e => {
          e.preventDefault();
          navigate('/');
          setMobileOpen(false);
        }}
      >
        <span className="brand-symbol">T</span>
        {!compact && <span>TOEIC Admin</span>}
      </a>
      <nav className="sidebar-navigation" aria-label="Điều hướng quản trị">
        <Menu
          theme="light"
          mode="inline"
          selectedKeys={[pathname]}
          items={compact ? groups.flatMap(g => g.children || [g]) : groups}
          onClick={({ key }) => {
            navigate(key);
            setMobileOpen(false);
          }}
        />
      </nav>
    </div>
  );

  return (
    <Layout className="admin-shell">
      <a className="skip-link" href="#main-content">Chuyển đến nội dung</a>
      {!mobile && (
        <Sider width={216} collapsedWidth={64} collapsed={collapsed} className="admin-sidebar" trigger={null}>
          {sidebar(collapsed)}
        </Sider>
      )}
      <Drawer
        open={mobileOpen}
        onClose={() => setMobileOpen(false)}
        placement="left"
        width={240}
        styles={{ body: { padding: 0, background: '#ffffff' } }}
        title="Danh mục"
      >
        {sidebar()}
      </Drawer>
      <Layout className="admin-main">
        <Header className="admin-header">
          <div className="header-left">
            <Button
              type="text"
              aria-label="Đóng mở menu"
              aria-expanded={mobile ? mobileOpen : !collapsed}
              icon={collapsed || mobile ? <MenuUnfoldOutlined /> : <MenuFoldOutlined />}
              onClick={() => (mobile ? setMobileOpen(true) : setCollapsed(!collapsed))}
            />
            <h1 className="header-page-title">{pageTitle}</h1>
          </div>
          <Dropdown
            trigger={['click']}
            menu={{ items: [{ key: 'logout', icon: <LogoutOutlined />, label: 'Đăng xuất', onClick: logout }] }}
          >
            <button className="account-button" aria-label={`Tài khoản ${name}`}>
              <Avatar size={26} style={{ background: '#f0fdfa', color: '#0f766e', fontSize: 12 }} icon={<UserOutlined />} />
              <span className="account-copy"><strong>{name}</strong></span>
              <DownOutlined />
            </button>
          </Dropdown>
        </Header>
        <Content className="admin-content" id="main-content" tabIndex={-1}>
          <div className="page-body"><Outlet /></div>
        </Content>
      </Layout>
    </Layout>
  );
}
