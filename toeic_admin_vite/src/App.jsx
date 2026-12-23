import React from "react";
import {
  BrowserRouter as Router,
  Routes,
  Route,
  Navigate,
} from "react-router-dom";
import { ConfigProvider } from "antd";
import viVN from "antd/locale/vi_VN";
import MainLayout from "./layouts/MainLayout";
import Login from "./pages/Login";
import Dashboard from "./pages/Dashboard";
import Tests from "./pages/Tests";
import Users from "./pages/Users";
import Questions from "./pages/Questions";
import Listening from "./pages/Listening";
import Vocabulary from "./pages/Vocabulary";
import TestAttempts from "./pages/TestAttempts";
const LearningAssessment = React.lazy(() => import("./assessmentMvp/LiveAssessmentApp"));
import "./App.css";
import theme from './theme';

const ProtectedRoute = ({ children }) => {
  const token =
    localStorage.getItem("adminToken") || sessionStorage.getItem("adminToken");

  return token ? children : <Navigate to="/login" replace />;
};

function App() {
  return (
    <ConfigProvider locale={viVN} theme={theme}>
      <Router>
        <Routes>
          <Route path="/login" element={<Login />} />
          <Route
            path="/"
            element={
              <ProtectedRoute>
                <MainLayout />
              </ProtectedRoute>
            }
          >
            <Route index element={<Dashboard />} />
            <Route path="tests" element={<Tests />} />
            <Route path="test-attempts" element={<TestAttempts />} />
            <Route path="questions" element={<Questions />} />
            <Route path="listening" element={<Listening />} />
            <Route path="vocabulary" element={<Vocabulary />} />
            <Route path="users" element={<Users />} />
            <Route path="learning-assessment" element={<React.Suspense fallback={<div>Đang tải báo cáo…</div>}><LearningAssessment /></React.Suspense>} />
          </Route>
          <Route path="*" element={<Navigate to="/" />} />
        </Routes>
      </Router>
    </ConfigProvider>
  );
}

export default App;

