// ============================================================================
// WEB ADMIN: QUẢN LÝ & TẠO ĐỀ THI (FULL / MINI / PART TEST)
// Giao diện tạo/sửa/xóa/xuất bản đề thi TOEIC trên Web Admin:
// - Hỗ trợ gán câu hỏi Tự động (theo cấu trúc Part & bộ đề) hoặc Chọn thủ công.
// - Khi bật "Dùng lại câu đã có ở đề khác", bảng chọn thủ công tự động hiển thị
//   cột "Đang thuộc đề" gắn Tag (Full/Mini/Part) để quản trị viên biết rõ.
// ============================================================================
import React, { useState, useEffect, useRef } from "react";
import {
  Table,
  Button,
  Input,
  Space,
  Card,
  Typography,
  Tag,
  Popconfirm,
  Modal,
  Form,
  InputNumber,
  Select,
  Switch,
  Row,
  Col,
  Alert,
  Spin,
  message,
} from "antd";
import {
  SearchOutlined,
  PlusOutlined,
  FileTextOutlined,
  EditOutlined,
  DeleteOutlined,
  EyeOutlined,
  ReloadOutlined,
} from "@ant-design/icons";
import { testsService } from "../services";
import api from "../services/api";

const { Title } = Typography;
const { Option } = Select;
const { TextArea } = Input;

const API_BASE = api.defaults.baseURL.replace(/\/api$/, "");

const resolveImg = (url) => {
  if (!url) return "";
  if (/^https?:\/\//i.test(url)) return url;
  return `${API_BASE}/${url.replace(/^\//, "")}`;
};

const DEFAULT_MINI_PART_COUNTS = { 1: 3, 2: 10, 3: 9, 4: 9, 5: 10, 6: 4, 7: 6 };
const MINI_100_PART_COUNTS = { 1: 3, 2: 12, 3: 18, 4: 15, 5: 15, 6: 8, 7: 29 };

const Tests = () => {
  const [sourceSets, setSourceSets] = useState([]);
  const [checkingAvailability, setCheckingAvailability] = useState(false);
  const [fullTestAvailability, setFullTestAvailability] = useState(null);
  const [fullTestError, setFullTestError] = useState(null);
  const [checkingFullTest, setCheckingFullTest] = useState(false);
  const availabilityRequest = useRef(0);
  const fullTestRequest = useRef(0);
  const questionRequest = useRef(0);
  const [tests, setTests] = useState([]);
  const [loading, setLoading] = useState(false);
  const [searchText, setSearchText] = useState("");
  const [filterType, setFilterType] = useState("all");
  const [filterPart, setFilterPart] = useState(null);
  const [isModalVisible, setIsModalVisible] = useState(false);
  const [editingTest, setEditingTest] = useState(null);
  const [form] = Form.useForm();
  const reuseAssignedWatch = Form.useWatch("reuseAssigned", form);
  const partNumberWatch = Form.useWatch("partNumber", form);
  const typeWatch = Form.useWatch("type", form);
  const fullTestQuickWatch = Form.useWatch("fullTestQuick", form);
  const miniTestQuickWatch = Form.useWatch("miniTestQuick", form);
  const miniPartCountsWatch = Form.useWatch("miniPartCounts", form);
  const isFullTestQuick = !editingTest && typeWatch === "Full Test" && Boolean(fullTestQuickWatch);
  const isMiniTestQuick = !editingTest && typeWatch === "Mini Test" && Boolean(miniTestQuickWatch);
  const isAnyQuickMode = isFullTestQuick || isMiniTestQuick;
  const miniTotalRequested = [1, 2, 3, 4, 5, 6, 7].reduce(
    (sum, pn) => sum + (Number(miniPartCountsWatch?.[pn] || 0) || 0),
    0
  );
  const miniHasShortage = Boolean(
    isMiniTestQuick &&
      fullTestAvailability &&
      fullTestAvailability.parts?.some(
        (p) => Number(miniPartCountsWatch?.[p.part_number] || 0) > p.available
      )
  );
  const [selectedQuestionIds, setSelectedQuestionIds] = useState([]);
  const [unassignedQuestions, setUnassignedQuestions] = useState([]);
  const [loadingQuestions, setLoadingQuestions] = useState(false);
  const [availableCount, setAvailableCount] = useState(null);
  const [existingBySource, setExistingBySource] = useState({ part: [], mini: [], full: [] });
  const [questionsPagination, setQuestionsPagination] = useState({
    current: 1,
    pageSize: 10,
    total: 0,
  });
  const [isAutoAssign, setIsAutoAssign] = useState(true);
  const [modalOpenTime, setModalOpenTime] = useState(0);
  const [detailModalVisible, setDetailModalVisible] = useState(false);
  const [testDetails, setTestDetails] = useState(null);
  const [detailLoading, setDetailLoading] = useState(false);

  useEffect(() => {
    const load = async () => {
      try {
        setLoading(true);
        const data = await testsService.getAll();
        const toUI = (row) => ({
          id: row.test_id,
          title: row.test_name,
          description: row.description,
          type:
            row.test_type === "full_test"
              ? "Full Test"
              : row.test_type === "mini_test"
              ? "Mini Test"
              : "Theo Part",
          parts: row.parts,
          sourceSets: Array.isArray(row.source_sets) ? row.source_sets : [],
        questionCount: row.total_questions ?? 0,
          timeLimit: row.time_limit ?? 60,
          status: row.publication_status === "unpublished" ? "Unpublished" : row.is_active === false ? "Draft" : "Published",
          createdAt: row.created_at ? String(row.created_at).split("T")[0] : "",
          attemptsCount: parseInt(row.attempts_count || 0),
        });
        setTests(Array.isArray(data) ? data.map(toUI) : []);
      } catch (e) {
        message.error("Không thể tải đề luyện thi");
        console.error(e);
      } finally {
        setLoading(false);
      }
    };
    load();
  }, []);

  // Tự động load câu hỏi khi modal mở và autoAssign = false
  useEffect(() => {
    if (isModalVisible) {
      const autoAssign = form.getFieldValue("autoAssign");
      const partNumber = form.getFieldValue("partNumber");
      if (!autoAssign && partNumber) {
        setTimeout(() => {
          loadUnassignedQuestions(1);
        }, 200);
      }
    } else {
      setSelectedQuestionIds([]);
      setUnassignedQuestions([]);
    }
  }, [isModalVisible, isAutoAssign, modalOpenTime]);

  const filteredTests = React.useMemo(() => {
    const q = searchText.trim().toLowerCase();
    return tests.filter((record) => {
      if (q) {
        const matchTitle = (record.title || "").toLowerCase().includes(q);
        const matchDesc = (record.description || "").toLowerCase().includes(q);
        if (!matchTitle && !matchDesc) return false;
      }
      if (filterType === "full" && record.type !== "Full Test") return false;
      if (filterType === "mini" && record.type !== "Mini Test") return false;
      if (filterType === "part" && (record.type === "Full Test" || record.type === "Mini Test")) return false;
      if (filterPart != null) {
        const parts = Array.isArray(record.parts) ? record.parts.map(Number) : [];
        if (!parts.includes(Number(filterPart))) return false;
      }
      return true;
    });
  }, [tests, searchText, filterType, filterPart]);

  const columns = [
    {
      title: "Tiêu đề",
      dataIndex: "title",
      key: "title",
      render: (text, record) => (
        <div>
          <strong>{text}</strong>
          {record.description && (
            <div style={{ fontSize: "12px", color: "#999" }}>
              {record.description}
            </div>
          )}
        </div>
      ),
    },
    {
      title: "Loại",
      dataIndex: "type",
      key: "type",
      render: (type) => {
        const colors = {
          "Theo Part": "blue",
          "Full Test": "purple",
          "Mini Test": "orange",
        };
        return <Tag color={colors[type]}>{type}</Tag>;
      },
    },
    {
      title: "Số câu hỏi",
      dataIndex: "questionCount",
      key: "questionCount",
      align: "center",
    },
    {
      title: "Thời gian (phút)",
      dataIndex: "timeLimit",
      key: "timeLimit",
      align: "center",
    },
    {
      title: "Trạng thái",
      dataIndex: "status",
      key: "status",
      render: (status) => (
        <Tag color={status === "Published" ? "success" : status === "Unpublished" ? "warning" : "default"}>
          {status === "Published" ? "Đã xuất bản" : status === "Unpublished" ? "Ngừng xuất bản" : "Bản nháp"}
        </Tag>
      ),
    },
    {
      title: "Thao tác",
      key: "action",
      width: 156,
      align: "center",
      render: (_, record) => {
        // Ràng buộc: Không cho sửa/xóa nếu đã có người làm bài
        const hasAttempts = (record.attemptsCount || 0) > 0;
        const disabledTooltip = hasAttempts
          ? `Không thể sửa/xóa: Đã có ${record.attemptsCount} lượt làm bài`
          : "";

        return (
          <Space
            size={4}
            wrap={false}
            style={{ display: "inline-flex", flexWrap: "nowrap", whiteSpace: "nowrap" }}
          >
            <Button
              type="text"
              aria-label="Xem chi tiết" icon={<EyeOutlined />}
              onClick={() => handleView(record)}
              title="Xem chi tiết"
            />
            <Button
              type="text"
              aria-label="Chỉnh sửa" icon={<EditOutlined />}
              onClick={() => handleEdit(record)}
              disabled={hasAttempts}
              title={hasAttempts ? disabledTooltip : "Chỉnh sửa"}
            />
            <Popconfirm
              title="Bạn có chắc chắn muốn xóa đề luyện thi này?"
              description="Đề sẽ được ẩn khỏi danh sách. Lịch sử và các lượt đang làm vẫn được giữ lại."
              onConfirm={() => handleDelete(record.id)}
              okText="Có"
              cancelText="Không"
            >
              <Button
                type="text"
                aria-label="Xóa" icon={<DeleteOutlined />}
                danger
                title="Xóa đề và giữ lịch sử"
              />
            </Popconfirm>
          </Space>
        );
      },
    },
  ];

  const handleAdd = () => {
    setEditingTest(null);
    form.resetFields();
    setSelectedQuestionIds([]);
    setUnassignedQuestions([]);
    setFullTestAvailability(null);
    setFullTestError(null);
    setExistingBySource({ part: [], mini: [], full: [] });
    setCheckingFullTest(false);
    setIsAutoAssign(true);
    form.setFieldsValue({
      type: "Theo Part",
      questionCount: 10,
      timeLimit: 30,
      publicationStatus: "draft",
      autoAssign: true,
      reuseAssigned: false,
      fullTestQuick: true,
      miniTestQuick: true,
      miniPartCounts: { ...DEFAULT_MINI_PART_COUNTS },
      partNumber: 5,
      sourceSet: undefined,
    });
    // Force refresh bằng cách update timestamp mỗi khi mở modal
    setModalOpenTime(Date.now());
    setIsModalVisible(true);
    api.get("/admin/questions/source-sets").then(setSourceSets).catch(() => message.error("Không thể tải danh sách bộ đề"));
    setTimeout(() => refreshAvailability(), 0);
  };

  const refreshFullTestAvailability = async (allowEmptySource = false) => {
    const requestId = ++fullTestRequest.current;
    const sourceSet = form.getFieldValue("sourceSet");
    setFullTestAvailability(null);
    setFullTestError(null);
    if (!sourceSet && !allowEmptySource) {
      setCheckingFullTest(false);
      return;
    }
    setCheckingFullTest(true);
    try {
      const result = await testsService.getFullTestAvailability({
        source_set: sourceSet || undefined,
        reuse_assigned: Boolean(form.getFieldValue("reuseAssigned")),
      });
      if (requestId === fullTestRequest.current) setFullTestAvailability(result);
    } catch (err) {
      if (requestId === fullTestRequest.current) {
        const msg = err?.response?.status === 404
          ? "Backend chưa cập nhật route mới. Vui lòng khởi động lại server toeic_be."
          : err?.response?.data?.error || err?.message || "Không thể kiểm tra số câu đủ 7 Part (hãy thử khởi động lại server toeic_be).";
        setFullTestError(msg);
        message.error(msg);
      }
    } finally {
      if (requestId === fullTestRequest.current) setCheckingFullTest(false);
    }
  };

  const refreshAvailability = async () => {
    const requestId = ++availabilityRequest.current;
    const pn = Number(form.getFieldValue('partNumber'));
    setAvailableCount(null);
    setExistingBySource({ part: [], mini: [], full: [] });
    if(!pn) {setCheckingAvailability(false); return;}
    setCheckingAvailability(true);
    try {
      const result = await testsService.getAvailability({
        part_number: pn,
        source_set: form.getFieldValue('sourceSet'),
        reuse_assigned: Boolean(form.getFieldValue('reuseAssigned')),
        exclude_test_id: editingTest?.id,
      });
      if(requestId === availabilityRequest.current) {
        setAvailableCount(Number(result.available || 0));
        setExistingBySource({
          part: Array.isArray(result.existing_part_tests) ? result.existing_part_tests : [],
          mini: Array.isArray(result.existing_mini_tests) ? result.existing_mini_tests : [],
          full: Array.isArray(result.existing_full_tests) ? result.existing_full_tests : [],
        });
      }
    } catch { if(requestId === availabilityRequest.current) message.error('Không thể kiểm tra số câu có thể chọn'); }
    finally {if(requestId === availabilityRequest.current) setCheckingAvailability(false);}
  };

  const renderDuplicateWarning = (list, heading) => {
    if (!Array.isArray(list) || list.length === 0) return null;
    return (
      <Alert
        type="warning"
        showIcon
        style={{ marginBottom: 8 }}
        message={heading}
        description={
          <div>
            <div>
              Đã tồn tại:{" "}
              {list.map((t, idx) => (
                <span key={t.test_id}>
                  {idx > 0 ? ", " : ""}
                  <strong>{t.test_name}</strong> ({t.total_questions ?? 0} câu ·{" "}
                  {t.publication_status === "published"
                    ? "Đã xuất bản"
                    : t.publication_status === "unpublished"
                    ? "Ngừng xuất bản"
                    : "Bản nháp"}
                  )
                </span>
              ))}
            </div>
            <div style={{ marginTop: 4 }}>
              Hãy kiểm tra lại danh sách đề để tránh tạo trùng do quên (vẫn có thể tạo mới với tên khác nếu cần).
            </div>
          </div>
        }
      />
    );
  };

  const loadUnassignedQuestions = async (page = 1, pageSize = questionsPagination.pageSize) => {
    const requestId = ++questionRequest.current;
    try {
      const values = form.getFieldsValue(["partNumber"]);
      const pn = Number(values.partNumber);

      if (!pn) {
        setUnassignedQuestions([]);
        setQuestionsPagination({
          ...questionsPagination,
          total: 0,
        });
        return;
      }

      setLoadingQuestions(true);

      const result = await testsService.getUnassignedQuestions({
        part_number: pn,
        page,
        limit: pageSize,
        source_set: form.getFieldValue("sourceSet"),
        reuse_assigned: Boolean(form.getFieldValue("reuseAssigned")),
        exclude_test_id: editingTest?.id,
      });

      if(requestId !== questionRequest.current) return;
      setUnassignedQuestions(result.questions || []);
      setQuestionsPagination({
        ...questionsPagination,
        pageSize,
        current: result.page || 1,
        total: result.total || 0,
      });
    } catch (error) {
      console.error("Error loading unassigned questions:", error);
      message.error("Không thể tải danh sách câu hỏi");
      setUnassignedQuestions([]);
      setQuestionsPagination({
        ...questionsPagination,
        total: 0,
      });
    } finally {
      if(requestId === questionRequest.current) setLoadingQuestions(false);
    }
  };

  const handleEdit = (record) => {
    // Force refresh bằng cách update timestamp mỗi khi mở modal
    setModalOpenTime(Date.now());
    // Ràng buộc: Không cho sửa nếu đã có người làm bài
    // Kiểm tra xem có người đã làm bài chưa
    if ((record.attemptsCount || 0) > 0) {
      Modal.error({
        title: "Không thể sửa đề luyện thi",
        content: `Đề luyện thi này đã có ${record.attemptsCount} lượt làm bài. Bạn có thể ngừng xuất bản đề hoặc tạo đề mới.`,
        okText: "Đã hiểu",
      });
      return;
    }

    form.resetFields();
    setAvailableCount(null);
    setEditingTest(record);
    setSelectedQuestionIds([]);
    setUnassignedQuestions([]);
    setIsAutoAssign(false); // Chỉ thêm câu khi người quản trị chủ động chọn.
    form.setFieldsValue({
      ...record,
      type: record.type === "Full Test" || record.type === "Mini Test" ? record.type : "Theo Part",
      partNumber: record.parts?.length === 1 ? record.parts[0] : undefined,
      sourceSet: record.sourceSets?.length === 1 ? record.sourceSets[0] : undefined,
      publicationStatus: record.status === "Published" ? "published" : record.status === "Unpublished" ? "unpublished" : "draft",
      autoAssign: false,
      reuseAssigned: false,
    });
    setIsModalVisible(true);
    setTimeout(() => refreshAvailability(), 0);
    api.get("/admin/questions/source-sets").then(setSourceSets).catch(() => message.error("Không thể tải danh sách bộ đề"));
  };

  const handleDelete = async (id) => {
    try {
      setLoading(true);
      await testsService.delete(id);
      const data = await testsService.getAll();
      const toUI = (row) => ({
        id: row.test_id,
        title: row.test_name,
        description: row.description,
        type:
          row.test_type === "full_test"
            ? "Full Test"
            : row.test_type === "mini_test"
            ? "Mini Test"
            : "Theo Part",
        parts: row.parts,
        sourceSets: Array.isArray(row.source_sets) ? row.source_sets : [],
        questionCount: row.total_questions ?? 0,
        timeLimit: row.time_limit ?? 60,
        status: row.publication_status === "unpublished" ? "Unpublished" : row.is_active === false ? "Draft" : "Published",
        createdAt: row.created_at ? String(row.created_at).split("T")[0] : "",
        attemptsCount: parseInt(row.attempts_count || 0),
      });
      setTests(Array.isArray(data) ? data.map(toUI) : []);
      message.success("Xóa đề luyện thi thành công!");
    } catch (e) {
      const errorMsg =
        e?.response?.data?.error || e?.message || "Xóa đề luyện thi thất bại";
      const errorCode = e?.response?.data?.code;

      // Ràng buộc: Hiển thị lỗi nếu có người đã làm bài
      // Hiển thị lỗi chi tiết nếu có người đã làm bài
      if (
        errorCode === "HAS_ATTEMPTS" ||
        (errorMsg.includes("đã có") && errorMsg.includes("lượt làm bài"))
      ) {
        Modal.error({
          title: "Không thể xóa đề luyện thi",
          content: errorMsg,
          okText: "Đã hiểu",
        });
      } else {
        message.error(errorMsg);
      }
      console.error(e);
    } finally {
      setLoading(false);
    }
  };

  const handleView = async (record) => {
    try {
      setDetailLoading(true);
      setDetailModalVisible(true);
      const response = await testsService.getById(record.id, true);
      setTestDetails({ ...response, attempts_count: record.attemptsCount || 0 });
    } catch (error) {
      message.error("Không thể tải chi tiết đề luyện thi");
      console.error(error);
      setDetailModalVisible(false);
    } finally {
      setDetailLoading(false);
    }
  };

  const handleRemoveQuestionFromTest = async (questionId) => {
    if (!testDetails?.test_id) return;
    try {
      await testsService.removeQuestion(testDetails.test_id, questionId);
      message.success("Đã gỡ câu hỏi khỏi đề thi (câu hỏi gốc vẫn được giữ trong ngân hàng)");
      const refreshed = await testsService.getById(testDetails.test_id, true);
      setTestDetails({ ...refreshed, attempts_count: testDetails.attempts_count || 0 });
      setTests((prev) =>
        prev.map((t) =>
          t.id === testDetails.test_id
            ? { ...t, questionCount: refreshed.questions?.length ?? t.questionCount }
            : t
        )
      );
    } catch (e) {
      message.error(e?.response?.data?.error || e?.message || "Không thể gỡ câu hỏi khỏi đề thi");
    }
  };

  // Xử lý bấm Lưu trên form Tạo đề thi / Chỉnh sửa đề thi
  const handleSubmit = async (values) => {
    try {
      if (!editingTest && values.type === "Full Test" && values.fullTestQuick) {
        if (!values.sourceSet) {
          message.warning("Vui lòng chọn Bộ đề nguồn để tạo nhanh Full Test 200 câu.");
          return;
        }
        if (checkingFullTest) {
          message.warning("Vui lòng chờ kiểm tra đủ 7 Part.");
          return;
        }
        if (fullTestAvailability && !fullTestAvailability.ready) {
          const shortParts = fullTestAvailability.parts
            .filter((p) => !p.enough)
            .map((p) => `Part ${p.part_number} (${p.available}/${p.required})`)
            .join(", ");
          message.error(`Bộ đề nguồn chưa đủ 200 câu: ${shortParts}`);
          return;
        }
        setLoading(true);
        setFullTestError(null);
        const result = await testsService.createFullTest({
          test_name: values.title,
          description: values.description,
          time_limit: Number(values.timeLimit) || 120,
          publication_status: values.publicationStatus,
          source_set: values.sourceSet,
          reuse_assigned: Boolean(values.reuseAssigned),
          selection_mode: "ordered",
        });
        message.success(
          `Tạo Full Test thành công với ${result?.assigned ?? 200} câu (đủ 7 Part)!`
        );
        const data = await testsService.getAll();
        const toUI = (row) => ({
          id: row.test_id,
          title: row.test_name,
          description: row.description,
          type:
            row.test_type === "full_test"
              ? "Full Test"
              : row.test_type === "mini_test"
              ? "Mini Test"
              : "Theo Part",
          parts: row.parts,
          sourceSets: Array.isArray(row.source_sets) ? row.source_sets : [],
          questionCount: row.total_questions ?? 0,
          timeLimit: row.time_limit ?? 60,
          status:
            row.publication_status === "unpublished"
              ? "Unpublished"
              : row.is_active === false
              ? "Draft"
              : "Published",
          createdAt: row.created_at ? String(row.created_at).split("T")[0] : "",
          attemptsCount: parseInt(row.attempts_count || 0),
        });
        setTests(Array.isArray(data) ? data.map(toUI) : []);
        setIsModalVisible(false);
        form.resetFields();
        setSelectedQuestionIds([]);
        setUnassignedQuestions([]);
        setFullTestAvailability(null);
        return;
      }

      if (!editingTest && values.type === "Mini Test" && values.miniTestQuick) {
        const partCounts = values.miniPartCounts || {};
        const totalReq = [1, 2, 3, 4, 5, 6, 7].reduce(
          (sum, pn) => sum + (Number(partCounts[pn] || 0) || 0),
          0
        );
        if (totalReq < 1 || totalReq > 200) {
          message.warning("Tổng số câu Mini Test phải từ 1 đến 200.");
          return;
        }
        if (checkingFullTest) {
          message.warning("Vui lòng chờ kiểm tra số câu khả dụng.");
          return;
        }
        if (miniHasShortage) {
          const shortParts = fullTestAvailability.parts
            .filter((p) => Number(partCounts[p.part_number] || 0) > p.available)
            .map((p) => `Part ${p.part_number} (cần ${partCounts[p.part_number]}, có ${p.available})`)
            .join(", ");
          const msg = `Không đủ câu hỏi: ${shortParts}`;
          setFullTestError(msg);
          message.error(msg);
          return;
        }
        setLoading(true);
        setFullTestError(null);
        const result = await testsService.createMiniTest({
          test_name: values.title,
          description: values.description,
          time_limit: Number(values.timeLimit) || 35,
          publication_status: values.publicationStatus,
          source_set: values.sourceSet || undefined,
          reuse_assigned: Boolean(values.reuseAssigned),
          selection_mode: "ordered",
          part_counts: partCounts,
        });
        const partCountUsed = Array.isArray(result?.parts_summary) ? result.parts_summary.length : 0;
        message.success(
          `Tạo Mini Test thành công với ${result?.assigned ?? totalReq} câu (${partCountUsed} Part)!`
        );
        const data = await testsService.getAll();
        const toUI = (row) => ({
          id: row.test_id,
          title: row.test_name,
          description: row.description,
          type:
            row.test_type === "full_test"
              ? "Full Test"
              : row.test_type === "mini_test"
              ? "Mini Test"
              : "Theo Part",
          parts: row.parts,
          sourceSets: Array.isArray(row.source_sets) ? row.source_sets : [],
          questionCount: row.total_questions ?? 0,
          timeLimit: row.time_limit ?? 60,
          status:
            row.publication_status === "unpublished"
              ? "Unpublished"
              : row.is_active === false
              ? "Draft"
              : "Published",
          createdAt: row.created_at ? String(row.created_at).split("T")[0] : "",
          attemptsCount: parseInt(row.attempts_count || 0),
        });
        setTests(Array.isArray(data) ? data.map(toUI) : []);
        setIsModalVisible(false);
        form.resetFields();
        setSelectedQuestionIds([]);
        setUnassignedQuestions([]);
        setFullTestAvailability(null);
        return;
      }

      if(values.autoAssign && values.partNumber && (checkingAvailability || availableCount === null)) { message.warning('Vui lòng chờ kiểm tra số câu có thể chọn.'); return; }
      const allowEmptyShell = values.type === 'Full Test' || values.type === 'Mini Test';
      if(!values.autoAssign && selectedQuestionIds.length === 0 && !editingTest && !(allowEmptyShell && !values.partNumber)) { message.warning('Chọn ít nhất một câu hỏi hoặc để trống Part để tạo khung đề.'); return; }
      setLoading(true);
      // Quy đổi loại đề hiển thị (Full Test / Mini Test / Listening / Reading) sang test_type của Backend
      const typeMap = (t) =>
        t === "Full Test"
          ? "full_test"
          : t === "Mini Test"
          ? "mini_test"
          : "part_test";
      const payload = {
        test_name: values.title,
        test_type: typeMap(values.type),
        description: values.description,
        time_limit: Number(values.timeLimit),
        parts:
          values.type === "Full Test" || values.type === "Mini Test"
            ? values.partNumber
              ? [Number(values.partNumber)]
              : [1, 2, 3, 4, 5, 6, 7]
            : values.partNumber
            ? [Number(values.partNumber)]
            : values.type === "Listening"
            ? [1, 2, 3, 4]
            : [5, 6, 7],
        publication_status: values.publicationStatus,
      };

      // Nhánh 1: Đang chỉnh sửa đề đã có -> cập nhật thông tin đề và gán thêm câu hỏi (tự động hoặc thủ công)
      if (editingTest) {
        await testsService.update(editingTest.id, payload);
        if (values.autoAssign && values.partNumber && values.questionCount) {
          const result = await testsService.autoGenerate({
            test_id: editingTest.id,
            part_number: Number(values.partNumber),
            total_questions: Number(values.questionCount),
            source_set: values.sourceSet,
            reuse_assigned: Boolean(values.reuseAssigned),
            selection_mode: "ordered",
          });
          if (result.assigned > 0) {
            message.success(`Đã gán ${result.assigned} câu hỏi`);
          } else {
            // Hiển thị cảnh báo nếu không gán được câu hỏi nào
            const warningMsg =
              result.warning || "Không tìm thấy câu hỏi phù hợp để gán";
            message.warning(warningMsg);
          }
        } else if (!values.autoAssign && selectedQuestionIds.length > 0) {
          // Gán câu hỏi thủ công khi edit
          const result = await testsService.assignQuestions({
            test_id: editingTest.id,
            question_ids: selectedQuestionIds,
          });
          message.success(`Đã gán ${result.assigned} câu hỏi vào đề luyện thi`);
        } else {
          message.success("Cập nhật đề luyện thi thành công");
        }
      } else {
        // Nhánh 2: Tạo đề thi mới (gồm tạo khung đề rỗng hoặc tạo đề kèm gán câu hỏi ngay)
        let newTestId = null;

        if (values.partNumber && (values.autoAssign || selectedQuestionIds.length > 0)) {
          // Tạo đề mới đồng thời gán câu hỏi (tự động theo Part/bộ đề hoặc theo danh sách đã tick thủ công)
          const requested = values.autoAssign ? Number(values.questionCount) : selectedQuestionIds.length;
          const result = await testsService.createWithQuestions({
            ...payload,
            part_number: Number(values.partNumber),
            total_questions: requested,
            question_ids: values.autoAssign ? undefined : selectedQuestionIds,
            source_set: values.sourceSet,
            reuse_assigned: Boolean(values.reuseAssigned),
            selection_mode: "ordered",
          });
          const assigned = Number(
            result?.assigned ??
              (Array.isArray(result?.questions) ? result.questions.length : 0)
          );
          if (assigned === 0) {
            // Hiển thị cảnh báo nếu không gán được câu hỏi nào
            const warningMsg =
              result?.warning ||
              `Không tìm thấy câu hỏi phù hợp để gán cho Part ${values.partNumber}`;
            message.warning(warningMsg);
          } else if (assigned < requested) {
            message.warning(
              `Chỉ gán được ${assigned}/${requested} câu hỏi (không đủ câu chưa gán ở Part ${values.partNumber})`
            );
          } else {
            message.success(
              `Tạo đề luyện thi và gán ${assigned} câu hỏi thành công`
            );
          }
          newTestId = result?.test?.test_id;
        } else {
          // Tạo test rỗng
          const result = await testsService.create(payload);
          newTestId = result?.test_id || result?.id;
          message.success("Tạo đề luyện thi thành công");

          // Nếu có câu hỏi được chọn, gán vào test
          if (
            !values.autoAssign &&
            selectedQuestionIds.length > 0 &&
            newTestId
          ) {
            const assignResult = await testsService.assignQuestions({
              test_id: newTestId,
              question_ids: selectedQuestionIds,
            });
            message.success(
              `Đã gán ${assignResult.assigned} câu hỏi vào đề luyện thi`
            );
          }
        }
      }

      const data = await testsService.getAll();
      const toUI = (row) => ({
        id: row.test_id,
        title: row.test_name,
        description: row.description,
        type:
          row.test_type === "full_test"
            ? "Full Test"
            : row.test_type === "mini_test"
            ? "Mini Test"
            : "Theo Part",
        parts: row.parts,
        sourceSets: Array.isArray(row.source_sets) ? row.source_sets : [],
        questionCount: row.total_questions ?? 0,
        timeLimit: row.time_limit ?? 60,
        status: row.publication_status === "unpublished" ? "Unpublished" : row.is_active === false ? "Draft" : "Published",
        createdAt: row.created_at ? String(row.created_at).split("T")[0] : "",
        attemptsCount: parseInt(row.attempts_count || 0),
      });
      setTests(Array.isArray(data) ? data.map(toUI) : []);

      setIsModalVisible(false);
      form.resetFields();
      setSelectedQuestionIds([]);
      setUnassignedQuestions([]);
    } catch (e) {
      const errorMsg =
        e?.response?.data?.error || e?.message || "Lưu đề luyện thi thất bại";
      const errorCode = e?.response?.data?.code;

      // Ràng buộc: Hiển thị lỗi nếu có người đã làm bài
      // Hiển thị lỗi chi tiết nếu có người đã làm bài
      if (
        errorCode === "HAS_ATTEMPTS" ||
        (errorMsg.includes("đã có") && errorMsg.includes("lượt làm bài"))
      ) {
        Modal.error({
          title: "Không thể sửa đề luyện thi",
          content: errorMsg,
          okText: "Đã hiểu",
        });
      } else {
        const friendlyMsg = e?.response?.status === 404
          ? "API tạo nhanh đề chưa sẵn sàng trên backend. Vui lòng khởi động lại server toeic_be."
          : errorMsg;
        if (isAnyQuickMode) setFullTestError(friendlyMsg);
        message.error(friendlyMsg);
      }
      console.error(e);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="tests-page">


      <Card className="tests-card table-panel">
        <div className="table-toolbar" style={{ flexWrap: "wrap", gap: 10 }}>
            <Button type="primary" icon={<PlusOutlined />} onClick={handleAdd}>
              Tạo đề luyện thi
            </Button>
            <Space wrap size={8}>
              <Select
                aria-label="Lọc theo loại đề"
                value={filterType}
                onChange={(val) => {
                  setFilterType(val);
                  if (val === "full" || val === "mini") setFilterPart(null);
                }}
                style={{ width: 165 }}
                options={[
                  { value: "all", label: "Tất cả loại đề" },
                  { value: "full", label: "Full Test" },
                  { value: "mini", label: "Mini Test" },
                  { value: "part", label: "Theo Part (1–7)" },
                ]}
              />
              <Select
                aria-label="Lọc theo Part"
                placeholder="Chọn Part (1–7)"
                allowClear
                value={filterPart}
                onChange={(val) => setFilterPart(val ?? null)}
                style={{ width: 145 }}
                options={[1, 2, 3, 4, 5, 6, 7].map((p) => ({
                  value: p,
                  label: `Part ${p}`,
                }))}
              />
              <Space.Compact style={{ width: 260 }}>
                <Input
                  placeholder="Tìm kiếm đề luyện thi"
                  aria-label="Tìm kiếm đề luyện thi"
                  allowClear
                  value={searchText}
                  onChange={(e) => setSearchText(e.target.value)}
                  onPressEnter={() => {}}
                />
                <Button aria-label="Tìm kiếm" icon={<SearchOutlined />} onClick={() => {}} />
              </Space.Compact>
            </Space>
        </div>

        <Table
          className="tests-table"
          scroll={{ x: 860 }}
          columns={columns}
          dataSource={filteredTests}
          rowKey="id"
          loading={loading}
          rowClassName={() => "tests-row"}
          pagination={{
            showSizeChanger: true,
            showQuickJumper: true,
            showTotal: (total, range) =>
              `${range[0]}-${range[1]} của ${total} đề luyện thi`,
          }}
        />
      </Card>

      <Modal
        className="test-editor-modal"
        title={editingTest ? "Chỉnh sửa đề luyện thi" : "Tạo đề luyện thi mới"}
        open={isModalVisible}
        onCancel={() => {
          setIsModalVisible(false);
          setSelectedQuestionIds([]);
          setUnassignedQuestions([]);
        }}
        centered
        width={980}
        style={{ maxWidth: 'calc(100vw - 32px)' }}
        styles={{ body: { overflowY: 'auto', overflowX: 'hidden', paddingTop: 8, paddingRight: 8 } }}
        footer={[
          <Button key="cancel" onClick={() => setIsModalVisible(false)}>Hủy</Button>,
          <Button
            key="submit"
            type="primary"
            htmlType="submit"
            form="test-editor-form"
            loading={loading}
            disabled={
              (isAutoAssign && checkingAvailability) ||
              (isFullTestQuick && (checkingFullTest || (fullTestAvailability && !fullTestAvailability.ready))) ||
              (isMiniTestQuick && (checkingFullTest || miniTotalRequested < 1 || miniTotalRequested > 200 || miniHasShortage))
            }
          >
            {editingTest
              ? "Cập nhật"
              : isFullTestQuick
              ? "Tạo Full Test (200 câu)"
              : isMiniTestQuick
              ? `Tạo Mini Test (${miniTotalRequested} câu)`
              : "Tạo mới"}
          </Button>,
        ]}
      >
        <Form
          id="test-editor-form"
          form={form}
          layout="vertical"
          onFinish={handleSubmit}
          onValuesChange={(changed) => {
            if ('sourceSet' in changed || 'reuseAssigned' in changed) {
              setSelectedQuestionIds([]); setUnassignedQuestions([]);
              if (!editingTest && form.getFieldValue("type") === "Full Test" && form.getFieldValue("fullTestQuick")) {
                refreshFullTestAvailability(false);
              } else if (!editingTest && form.getFieldValue("type") === "Mini Test" && form.getFieldValue("miniTestQuick")) {
                refreshFullTestAvailability(true);
              } else {
                refreshAvailability();
                if(!form.getFieldValue('autoAssign')) loadUnassignedQuestions(1);
              }
            }
            if ('fullTestQuick' in changed) {
              if (changed.fullTestQuick) {
                form.setFieldsValue({ partNumber: undefined, autoAssign: false });
                setIsAutoAssign(false);
                refreshFullTestAvailability(false);
              } else {
                setFullTestAvailability(null);
                setFullTestError(null);
              }
            }
            if ('miniTestQuick' in changed) {
              if (changed.miniTestQuick) {
                form.setFieldsValue({
                  partNumber: undefined,
                  autoAssign: false,
                  miniPartCounts: form.getFieldValue("miniPartCounts") || { ...DEFAULT_MINI_PART_COUNTS },
                });
                setIsAutoAssign(false);
                refreshFullTestAvailability(true);
              } else {
                setFullTestAvailability(null);
                setFullTestError(null);
              }
            }
            if (changed.partNumber !== undefined) {
              const pn = Number(changed.partNumber);
              refreshAvailability();
              // Reload questions nếu autoAssign = false
              const autoAssign = form.getFieldValue("autoAssign");
              if (!autoAssign && pn) {
                setSelectedQuestionIds([]);
                // Reset pagination về trang 1
                setQuestionsPagination({
                  ...questionsPagination,
                  current: 1,
                });
                // Load câu hỏi của part mới
                setTimeout(() => {
                  loadUnassignedQuestions(1);
                }, 50);
              } else if (!pn) {
                setSelectedQuestionIds([]);
                setUnassignedQuestions([]);
              }
            }
            if (changed.type !== undefined) {
              const t = changed.type;
              if (t === "Full Test") {
                form.setFieldsValue({
                  partNumber: undefined,
                  ...(editingTest ? {} : { timeLimit: 120, reuseAssigned: true, autoAssign: false, fullTestQuick: true }),
                });
                if (!editingTest) {
                  setIsAutoAssign(false);
                  setTimeout(() => refreshFullTestAvailability(false), 0);
                }
              } else if (t === "Mini Test") {
                form.setFieldsValue({
                  partNumber: undefined,
                  ...(editingTest ? {} : { timeLimit: 35, reuseAssigned: true, autoAssign: false, miniTestQuick: true, miniPartCounts: { ...DEFAULT_MINI_PART_COUNTS } }),
                });
                if (!editingTest) {
                  setIsAutoAssign(false);
                  setTimeout(() => refreshFullTestAvailability(true), 0);
                }
              } else if (t === "Theo Part") {
                const pn = Number(form.getFieldValue("partNumber"));
                if (!pn) form.setFieldsValue({ partNumber: 5 });
              }
              setTimeout(() => {
                refreshAvailability();
                if (!form.getFieldValue("autoAssign") && form.getFieldValue("partNumber")) {
                  loadUnassignedQuestions(1);
                }
              }, 0);
            }
            
            if (changed.autoAssign !== undefined) {
              setIsAutoAssign(changed.autoAssign);
              form.setFields([{name:'questionCount',errors:[]}]);
              if(!changed.autoAssign && editingTest) form.setFieldsValue({questionCount:editingTest.questionCount});
              if (!changed.autoAssign) {
                // Tắt autoAssign: load danh sách câu hỏi nếu đã có partNumber
                const partNumber = form.getFieldValue("partNumber");
                if (partNumber) {
                  setSelectedQuestionIds([]);
                  setQuestionsPagination({
                    ...questionsPagination,
                    current: 1,
                  });
                  setTimeout(() => {
                    loadUnassignedQuestions(1);
                  }, 50);
                }
              } else {
                // Bật autoAssign: clear selection
                setSelectedQuestionIds([]);
                setUnassignedQuestions([]);
              }
            }
          }}
        >
          <div style={{ fontSize: 12, fontWeight: 600, color: "#666", textTransform: "uppercase", letterSpacing: 0.4, marginBottom: 8 }}>
            1. Thông tin đề thi
          </div>
          <Form.Item
            name="title"
            label="Tiêu đề"
            style={{ marginBottom: 12 }}
            rules={[
              { required: true, message: "Vui lòng nhập tiêu đề!" },
              { validator: (_, value) => {
                const normalize = name => String(name || '').normalize('NFKC').trim().replace(/\s+/gu, ' ').toLocaleLowerCase('vi');
                const name = normalize(value);
                // Quy tắc required phía trên hiển thị lỗi bỏ trống; validator này chỉ kiểm tra trùng tên.
                if (!name) return Promise.resolve();
                if (tests.some(test => test.id !== editingTest?.id && normalize(test.title) === name)) return Promise.reject(new Error('Tên đề thi đã tồn tại. Vui lòng chọn tên khác.'));
                return Promise.resolve();
              } },
            ]}
          >
            <Input placeholder="Ví dụ: Part 5 - Test 9 hoặc Mini Test 3" />
          </Form.Item>

          <Form.Item name="description" label="Mô tả" style={{ marginBottom: 12 }}>
            <TextArea rows={2} placeholder="Mô tả ngắn hiển thị trên thẻ đề (tùy chọn)" />
          </Form.Item>

          <Row gutter={12}>
            <Col xs={24} sm={8}>
              <Form.Item
                name="type"
                label="Loại đề"
                style={{ marginBottom: 12 }}
                rules={[{ required: true, message: "Vui lòng chọn loại đề!" }]}
              >
                <Select placeholder="Chọn loại đề">
                  <Option value="Theo Part">Theo Part</Option>
                  <Option value="Mini Test">Mini Test</Option>
                  <Option value="Full Test">Full Test</Option>
                </Select>
              </Form.Item>
            </Col>
            <Col xs={12} sm={8}>
              <Form.Item
                name="timeLimit"
                label="Thời gian (phút)"
                style={{ marginBottom: 12 }}
                rules={[{ required: true, message: "Vui lòng nhập thời gian!" }]}
              >
                <InputNumber min={1} max={180} placeholder="Phút" style={{ width: "100%" }} />
              </Form.Item>
            </Col>
            <Col xs={12} sm={8}>
              <Form.Item name="publicationStatus" label="Trạng thái" style={{ marginBottom: 12 }} rules={[{ required: true }]}>
                <Select options={[
                  { value: "draft", label: "Bản nháp" },
                  { value: "published", label: "Đã xuất bản" },
                  { value: "unpublished", label: "Ngừng xuất bản" },
                ]} />
              </Form.Item>
            </Col>
          </Row>

          <Form.Item shouldUpdate={(p, c) => p.type !== c.type} noStyle>
            {({ getFieldValue }) => {
              const t = getFieldValue("type");
              if (t === "Mini Test") {
                return (
                  <div style={{ fontSize: 12, color: "#666", marginTop: -6, marginBottom: 12 }}>
                    Thời gian mặc định; học viên chọn Part, số câu và thời gian khi bắt đầu.
                  </div>
                );
              }
              return null;
            }}
          </Form.Item>

          <div style={{ background: "#fafafa", border: "1px solid #f0f0f0", borderRadius: 8, padding: "12px 16px 4px", marginTop: 4 }}>
            <div style={{ fontSize: 12, fontWeight: 600, color: "#666", textTransform: "uppercase", letterSpacing: 0.4, marginBottom: 10 }}>
              {editingTest ? "2. Thêm câu hỏi (không bắt buộc)" : "2. Chọn câu hỏi cho đề"}
            </div>
            {!editingTest && typeWatch === "Full Test" && (
              <Form.Item
                name="fullTestQuick"
                label="Tạo nhanh đủ 7 Part (200 câu) theo 1 bộ đề nguồn"
                valuePropName="checked"
                style={{ marginBottom: 12 }}
                extra="Bật: tự động lấy đủ Part 1 (6) → Part 7 (54) = 200 câu trong 1 lần bấm. Tắt: tạo khung đề hoặc gán từng Part."
              >
                <Switch />
              </Form.Item>
            )}
            {!editingTest && typeWatch === "Mini Test" && (
              <Form.Item
                name="miniTestQuick"
                label="Tạo nhanh Mini Test nhiều Part trong 1 lần bấm"
                valuePropName="checked"
                style={{ marginBottom: 12 }}
                extra="Bật: nhập số câu cho từng Part (để 0 nếu bỏ qua Part đó) và tạo trong 1 lần bấm. Tắt: tạo khung đề hoặc gán từng Part."
              >
                <Switch />
              </Form.Item>
            )}
            {isMiniTestQuick ? (
              <>
                <Row gutter={12} align="top">
                  <Col xs={24} sm={14}>
                    <Form.Item
                      name="sourceSet"
                      label="Bộ đề nguồn (tùy chọn)"
                      style={{ marginBottom: 12 }}
                    >
                      <Select
                        showSearch
                        allowClear
                        placeholder="Tất cả bộ đề (hoặc chọn 1 bộ đề cụ thể)"
                        options={sourceSets.map((value) => ({ value, label: value }))}
                      />
                    </Form.Item>
                  </Col>
                  <Col xs={24} sm={10}>
                    <Form.Item
                      name="reuseAssigned"
                      label="Dùng lại câu đã có ở đề khác"
                      valuePropName="checked"
                      style={{ marginBottom: 12 }}
                      tooltip="Bật để cho phép dùng lại câu đã gán ở các đề khác."
                    >
                      <Switch />
                    </Form.Item>
                  </Col>
                </Row>

                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 8, marginBottom: 8 }}>
                  <span style={{ fontSize: 12, fontWeight: 600, color: "#444" }}>
                    Số câu theo từng Part (Tổng: <strong style={{ color: miniTotalRequested > 200 || miniTotalRequested < 1 ? "#cf1322" : "#1677ff" }}>{miniTotalRequested}</strong> câu)
                  </span>
                  <Space size={6}>
                    <Button
                      size="small"
                      onClick={() => {
                        form.setFieldsValue({ miniPartCounts: { ...DEFAULT_MINI_PART_COUNTS }, timeLimit: 35 });
                        setFullTestError(null);
                      }}
                    >
                      Mẫu 51 câu (35p)
                    </Button>
                    <Button
                      size="small"
                      onClick={() => {
                        form.setFieldsValue({ miniPartCounts: { ...MINI_100_PART_COUNTS }, timeLimit: 60 });
                        setFullTestError(null);
                      }}
                    >
                      Mẫu 100 câu (60p)
                    </Button>
                  </Space>
                </div>

                <Row gutter={[8, 8]} style={{ marginBottom: 12 }}>
                  {[1, 2, 3, 4, 5, 6, 7].map((pn) => {
                    const partInfo = fullTestAvailability?.parts?.find((p) => p.part_number === pn);
                    const avail = partInfo?.available;
                    const req = Number(miniPartCountsWatch?.[pn] || 0);
                    const over = avail !== undefined && req > avail;
                    return (
                      <Col xs={12} sm={6} key={pn}>
                        <Form.Item
                          name={["miniPartCounts", pn]}
                          label={
                            <span style={{ fontSize: 12 }}>
                              Part {pn}{" "}
                              {avail !== undefined && (
                                <span style={{ color: over ? "#cf1322" : "#888", fontWeight: 400 }}>
                                  (có {avail})
                                </span>
                              )}
                            </span>
                          }
                          style={{ marginBottom: 4 }}
                        >
                          <InputNumber
                            min={0}
                            max={avail !== undefined ? avail : 200}
                            step={[3, 4].includes(pn) ? 3 : pn === 6 ? 4 : 1}
                            status={over ? "error" : undefined}
                            style={{ width: "100%" }}
                          />
                        </Form.Item>
                      </Col>
                    );
                  })}
                </Row>

                <div style={{ fontSize: 12, color: "#666", marginBottom: 10 }}>
                  Gợi ý: Part 3 & 4 mỗi nhóm 3 câu (nhập bội số của 3), Part 6 mỗi đoạn 4 câu (nhập bội số của 4). Nhập <strong>0</strong> để bỏ qua Part.
                </div>

                <div style={{ marginBottom: 12 }}>
                  {fullTestError && (
                    <Alert
                      type="error"
                      showIcon
                      message={fullTestError}
                      style={{ marginBottom: 8 }}
                    />
                  )}
                  {checkingFullTest && (
                    <Space size={8}><Spin size="small" /><span style={{ fontSize: 12, color: "#666" }}>Đang kiểm tra số câu khả dụng 7 Part...</span></Space>
                  )}
                  {!checkingFullTest &&
                    fullTestAvailability?.source_set &&
                    renderDuplicateWarning(
                      fullTestAvailability.existing_mini_tests,
                      `Cảnh báo: Bộ đề "${fullTestAvailability.source_set}" đã được dùng để tạo Mini Test trước đó!`
                    )}
                  {!checkingFullTest && miniHasShortage && (
                    <Alert
                      type="warning"
                      showIcon
                      message="Một số Part có số câu yêu cầu vượt quá số câu hiện có. Hãy giảm số câu, đổi bộ đề nguồn hoặc bật dùng lại câu."
                    />
                  )}
                </div>
              </>
            ) : isFullTestQuick ? (
              <>
                <Row gutter={12} align="top">
                  <Col xs={24} sm={14}>
                    <Form.Item
                      name="sourceSet"
                      label="Bộ đề nguồn (bắt buộc)"
                      style={{ marginBottom: 12 }}
                      rules={[{ required: true, message: "Vui lòng chọn Bộ đề nguồn!" }]}
                    >
                      <Select
                        showSearch
                        allowClear
                        placeholder="Chọn bộ đề nguồn (ví dụ: ETS 2026 Test 2)"
                        options={sourceSets.map((value) => ({ value, label: value }))}
                      />
                    </Form.Item>
                  </Col>
                  <Col xs={24} sm={10}>
                    <Form.Item
                      name="reuseAssigned"
                      label="Dùng lại câu đã có ở đề khác"
                      valuePropName="checked"
                      style={{ marginBottom: 12 }}
                      tooltip="Bật để cho phép dùng lại câu đã gán ở các đề Part Test / Mini Test khác."
                    >
                      <Switch />
                    </Form.Item>
                  </Col>
                </Row>
                <div style={{ marginBottom: 12 }}>
                  {fullTestError && (
                    <Alert
                      type="error"
                      showIcon
                      message={fullTestError}
                      style={{ marginBottom: 8 }}
                    />
                  )}
                  {checkingFullTest ? (
                    <Space size={8}><Spin size="small" /><span style={{ fontSize: 12, color: "#666" }}>Đang kiểm tra đủ 7 Part (200 câu)...</span></Space>
                  ) : fullTestAvailability ? (
                    <div>
                      <Space wrap size={[6, 6]} style={{ marginBottom: 8 }}>
                        {fullTestAvailability.parts.map((p) => (
                          <Tag key={p.part_number} color={p.enough ? "success" : "error"}>
                            Part {p.part_number}: {p.available}/{p.required} {p.enough ? "✓" : "✗"}
                          </Tag>
                        ))}
                      </Space>
                      {renderDuplicateWarning(
                        fullTestAvailability.existing_full_tests,
                        `Cảnh báo: Bộ đề "${fullTestAvailability.source_set}" đã được dùng để tạo Full Test trước đó!`
                      )}
                      <Alert
                        type={fullTestAvailability.ready ? "success" : "warning"}
                        showIcon
                        message={
                          fullTestAvailability.ready
                            ? `Sẵn sàng tạo Full Test chuẩn 200/200 câu từ bộ đề "${fullTestAvailability.source_set}".`
                            : `Bộ đề "${fullTestAvailability.source_set}" hiện chỉ đạt ${fullTestAvailability.total_available}/200 câu. Hãy bổ sung các Part màu đỏ hoặc bật "Dùng lại câu đã có ở đề khác".`
                        }
                      />
                    </div>
                  ) : (
                    <div style={{ fontSize: 12, color: "#666" }}>
                      Chọn <strong>Bộ đề nguồn</strong> để hệ thống tự kiểm tra đủ 200 câu (Part 1: 6, Part 2: 25, Part 3: 39, Part 4: 30, Part 5: 30, Part 6: 16, Part 7: 54).
                    </div>
                  )}
                </div>
              </>
            ) : (
            <>
            <div style={{ fontSize: 12, color: "#666", marginBottom: 12 }}>
              {editingTest
                ? <>Đề hiện có <strong>{editingTest.questionCount ?? 0}</strong> câu{editingTest.sourceSets?.length ? <> · Bộ đề nguồn: <strong>{editingTest.sourceSets.join(", ")}</strong></> : null}. Để trống Part thì không thêm câu mới.</>
                : "Chọn Part, bộ đề nguồn và cách gán câu."}
            </div>
            <Form.Item shouldUpdate={(p, c) => p.type !== c.type} noStyle>
              {({ getFieldValue }) => {
                const t = getFieldValue("type");
                if (t === "Full Test" || t === "Mini Test") {
                  return (
                    <div style={{ fontSize: 12, color: "#666", marginBottom: 10 }}>
                      {!editingTest && <>Để trống <strong>Part</strong> nếu muốn tạo khung đề trước.</>}
                    </div>
                  );
                }
                return null;
              }}
            </Form.Item>
            <Row gutter={12}>
              <Col xs={24} sm={12}>
                <Form.Item name="partNumber" label="Part" style={{ marginBottom: 12 }}>
                  <Select placeholder="Chọn Part (1–7)" allowClear>
                    <Option value={1}>Part 1 · Mô tả tranh</Option>
                    <Option value={2}>Part 2 · Hỏi – Đáp</Option>
                    <Option value={3}>Part 3 · Hội thoại ngắn</Option>
                    <Option value={4}>Part 4 · Bài nói ngắn</Option>
                    <Option value={5}>Part 5 · Hoàn thành câu</Option>
                    <Option value={6}>Part 6 · Hoàn thành đoạn văn</Option>
                    <Option value={7}>Part 7 · Đọc hiểu</Option>
                  </Select>
                </Form.Item>
              </Col>
              <Col xs={24} sm={12}>
                <Form.Item name="sourceSet" label="Bộ đề nguồn" style={{ marginBottom: 12 }}>
                  <Select showSearch allowClear placeholder="Tất cả bộ đề" options={sourceSets.map(value => ({ value, label: value }))} />
                </Form.Item>
              </Col>
            </Row>
            {!editingTest && form.getFieldValue("sourceSet") && !checkingAvailability && (
              typeWatch === "Theo Part"
                ? renderDuplicateWarning(
                    existingBySource.part,
                    `Cảnh báo: Bộ đề "${form.getFieldValue("sourceSet")}" · Part ${partNumberWatch} đã được dùng để tạo đề luyện Part trước đó!`
                  )
                : typeWatch === "Mini Test"
                ? renderDuplicateWarning(
                    existingBySource.mini,
                    `Cảnh báo: Bộ đề "${form.getFieldValue("sourceSet")}" đã được dùng để tạo Mini Test trước đó!`
                  )
                : typeWatch === "Full Test"
                ? renderDuplicateWarning(
                    existingBySource.full,
                    `Cảnh báo: Bộ đề "${form.getFieldValue("sourceSet")}" đã được dùng để tạo Full Test trước đó!`
                  )
                : null
            )}

            <Row gutter={12} align="top">
              <Col xs={12} sm={8}>
                <Form.Item
                  name="autoAssign"
                  label="Tự động gán câu"
                  valuePropName="checked"
                  style={{ marginBottom: 8 }}
                  extra="Bật: tự chọn theo số lượng. Tắt: chọn câu trong danh sách."
                >
                  <Switch />
                </Form.Item>
              </Col>
              <Col xs={12} sm={8}>
                <Form.Item
                  name="reuseAssigned"
                  label="Dùng lại câu đã có ở đề khác"
                  valuePropName="checked"
                  style={{ marginBottom: 8 }}
                  tooltip="Bật để cho phép dùng lại câu đã gán ở đề khác."
                >
                  <Switch />
                </Form.Item>
              </Col>
              <Col xs={24} sm={8}>
                <Form.Item
                  shouldUpdate={(p, c) =>
                    p.partNumber !== c.partNumber ||
                    p.autoAssign !== c.autoAssign ||
                    p.questionCount !== c.questionCount ||
                    p.reuseAssigned !== c.reuseAssigned ||
                    p.sourceSet !== c.sourceSet
                  }
                  noStyle
                >
                  {({ getFieldValue }) => {
                    const hasPart = Boolean(getFieldValue("partNumber"));
                    const auto = Boolean(getFieldValue("autoAssign"));
                    if (!hasPart) return null;
                    return (
                      <Form.Item
                        name="questionCount"
                        label={auto ? (editingTest ? "Số câu cần thêm" : "Số câu cần gán") : "Số câu đã chọn"}
                        style={{ marginBottom: 8 }}
                        dependencies={["partNumber", "autoAssign", "sourceSet", "reuseAssigned"]}
                        extra={
                          <div style={{ fontSize: 12, color: availableCount === 0 || (availableCount !== null && Number(form.getFieldValue("questionCount")) > availableCount) ? "#cf1322" : "#666" }}>
                            {!auto
                              ? `Đã chọn ${selectedQuestionIds.length} câu trong danh sách.`
                              : checkingAvailability
                              ? "Đang kiểm tra số câu phù hợp…"
                              : availableCount === null
                              ? ""
                              : availableCount === 0
                              ? `Không có câu phù hợp. ${form.getFieldValue("reuseAssigned") ? "Đổi Part hoặc bộ đề nguồn." : "Đổi Part/bộ đề nguồn hoặc bật dùng lại câu."}`
                              : Number(form.getFieldValue("questionCount")) > availableCount
                              ? `Yêu cầu ${form.getFieldValue("questionCount")} câu, hiện chỉ có ${availableCount}. Hãy giảm số câu hoặc đổi lựa chọn.`
                              : `${editingTest ? "Có thể thêm" : "Có thể chọn"} tối đa ${availableCount} câu theo lựa chọn hiện tại.`}
                          </div>
                        }
                        rules={[
                          { required: auto, message: "Nhập số câu!" },
                          ({ getFieldValue: gf }) => ({
                            validator(_, value) {
                              if (!gf("autoAssign") || !gf("partNumber")) return Promise.resolve();
                              if (availableCount !== null && value > availableCount) {
                                return Promise.reject(new Error(`Số câu vượt quá mức hiện có (${availableCount}).`));
                              }
                              return Promise.resolve();
                            },
                          }),
                        ]}
                      >
                        <InputNumber min={1} max={200} disabled={!auto} style={{ width: "100%" }} />
                      </Form.Item>
                    );
                  }}
                </Form.Item>
              </Col>
            </Row>
          {/* Hiển thị bảng chọn câu hỏi khi tắt autoAssign */}
          {!isAutoAssign && form.getFieldValue("partNumber") && (
            <Form.Item label="Chọn câu hỏi">
              <Alert
                message={
                  <div
                    style={{
                      display: "flex",
                      justifyContent: "space-between",
                      alignItems: "center",
                    }}
                  >
                    <span>
                      Chọn các câu hỏi từ danh sách bên dưới để gán vào đề luyện thi
                    </span>
                    <Button
                      type="link"
                      icon={<ReloadOutlined />}
                      onClick={() => {
                        setSelectedQuestionIds([]);
                        loadUnassignedQuestions(1);
                      }}
                      style={{ padding: 0, height: "auto" }}
                    >
                      Làm mới
                    </Button>
                  </div>
                }
                type="info"
                style={{ marginBottom: 16 }}
              />
              <Spin spinning={loadingQuestions}>
                <Table
                  rowKey="question_id"
                  dataSource={unassignedQuestions}
                  pagination={{
                    current: questionsPagination.current,
                    pageSize: questionsPagination.pageSize,
                    total: questionsPagination.total,
                    showSizeChanger: true,
                    showQuickJumper: true,
                    showTotal: (total) => `Tổng ${total} câu hỏi`,
                    onChange: (page, pageSize) => {
                      setQuestionsPagination({
                        ...questionsPagination,
                        current: page,
                        pageSize,
                      });
                      loadUnassignedQuestions(page, pageSize);
                    },
                  }}
                  rowSelection={{
                    preserveSelectedRowKeys: true,
                    selectedRowKeys: selectedQuestionIds,
                    onChange: (selectedRowKeys) => {
                      setSelectedQuestionIds(selectedRowKeys);
                      form.setFieldsValue({questionCount:selectedRowKeys.length || 1});
                    },
                    getCheckboxProps: (record) => ({
                      disabled: false,
                    }),
                  }}
                  columns={[
                    {title:"Số câu gốc",dataIndex:"source_question_number",width:88,render:value=>value || "—"},
                    {title:"Bộ đề nguồn",dataIndex:"source_set",width:140,render:value=>value || "Chưa phân bộ"},
                    {
                      title: "Nội dung câu hỏi",
                      dataIndex: "question_text",
                      key: "question_text",
                      ellipsis: true,
                      render: (text) => text || "(Không có nội dung)",
                    },
                    ...(reuseAssignedWatch ? [{
                      title: "Đang thuộc đề",
                      dataIndex: "assigned_tests",
                      key: "assigned_tests",
                      width: 260,
                      render: (items, record) => {
                        if (!Array.isArray(items) || items.length === 0) {
                          return <span style={{ color: "#999", fontSize: 12 }}>Chưa gán</span>;
                        }
                        return (
                          <Space size={[4, 4]} wrap>
                            {items.map((t) => {
                              const color = t.test_type === "full_test" ? "purple"
                                : t.test_type === "mini_test" ? "orange"
                                : record.part_number <= 4 ? "blue" : "green";
                              return (
                                <Tag key={t.test_id} color={color} style={{ marginInlineEnd: 0, fontSize: 11 }}>
                                  {t.test_name}
                                </Tag>
                              );
                            })}
                          </Space>
                        );
                      },
                    }] : []),
                    {
                      title: "Đáp án đúng",
                      dataIndex: "correct_answer",
                      key: "correct_answer",
                      width: 96,
                      align: "center",
                    },
                  ]}
                  size="small"
                  style={{ maxHeight: 400, overflowY: "auto" }}
                />
                <div style={{ marginTop: 8, fontSize: 12, color: "#666" }}>
                  Đã chọn: <strong>{selectedQuestionIds.length}</strong> câu hỏi
                </div>
              </Spin>
            </Form.Item>
          )}
            </>
            )}
          </div>

        </Form>
      </Modal>

      <Modal
        title="Chi tiết đề luyện thi"
        open={detailModalVisible}
        onCancel={() => setDetailModalVisible(false)}
        footer={[
          <Button key="close" onClick={() => setDetailModalVisible(false)}>
            Đóng
          </Button>,
        ]}
        width={800}
        style={{ top: 20 }}
      >
        {detailLoading ? (
          <div style={{ textAlign: "center", padding: "40px 0" }}>
            Đang tải chi tiết...
          </div>
        ) : testDetails ? (
          <div>
            <div style={{ marginBottom: 24 }}>
              <h3>{testDetails.test_name}</h3>
              {testDetails.description && (
                <p style={{ color: "#666", marginBottom: 16 }}>
                  {testDetails.description}
                </p>
              )}
              <Row gutter={16}>
                <Col span={8}>
                  <div style={{ marginBottom: 8 }}>
                    <strong>Loại:</strong>{" "}
                    {testDetails.test_type === "full_test"
                      ? "Full Test"
                      : testDetails.test_type === "mini_test"
                      ? "Mini Test"
                      : "Theo Part"}
                  </div>
                  {(() => {
                    const sets = [
                      ...new Set(
                        (testDetails.questions || [])
                          .map((q) => q.source_set)
                          .filter(Boolean)
                      ),
                    ];
                    return sets.length > 0 ? (
                      <div style={{ marginBottom: 8 }}>
                        <strong>Bộ đề nguồn:</strong>{" "}
                        {sets.map((s) => (
                          <Tag key={s} style={{ marginTop: 2 }}>{s}</Tag>
                        ))}
                      </div>
                    ) : null;
                  })()}
                </Col>
                <Col span={8}>
                  <div style={{ marginBottom: 8 }}>
                    <strong>Tổng câu hỏi:</strong>{" "}
                    {testDetails.total_questions || 0}
                  </div>
                  <div style={{ marginBottom: 8 }}>
                    <strong>Thời gian:</strong> {testDetails.time_limit || 60}{" "}
                    phút
                  </div>
                </Col>
                <Col span={8}>
                  <div style={{ marginBottom: 8 }}>
                    <strong>Trạng thái:</strong>
                    <Tag color={testDetails.is_active ? "success" : "default"}>
                      {testDetails.publication_status === "unpublished" ? "Ngừng xuất bản" : testDetails.is_active ? "Đã xuất bản" : "Bản nháp"}
                    </Tag>
                  </div>
                  <div style={{ marginBottom: 8 }}>
                    <strong>Ngày tạo:</strong>{" "}
                    {testDetails.created_at
                      ? String(testDetails.created_at).split("T")[0]
                      : ""}
                  </div>
                </Col>
              </Row>
            </div>

            <div>
              <h4>Danh sách câu hỏi</h4>
              {Array.isArray(testDetails.questions) &&
              testDetails.questions.length > 0 ? (
                <div style={{ maxHeight: 400, overflowY: "auto" }}>
                  {(() => {
                    // Group questions by passage for Part 6/7
                    const passages = {};
                    const standaloneQuestions = [];

                    testDetails.questions.forEach((q) => {
                      if (q.passage_id) {
                        if (!passages[q.passage_id]) {
                          passages[q.passage_id] = {
                            key: q.passage_id,
                            title:
                              q.passage_title || `Đoạn văn ${q.passage_id}`,
                            content: q.passage_content || "",
                            questions: [],
                          };
                        }
                        passages[q.passage_id].questions.push(q);
                      } else {
                        standaloneQuestions.push(q);
                      }
                    });

                    return (
                      <div>
                        {/* Render passages with their questions */}
                        {Object.values(passages).map((passage) => (
                          <div
                            key={passage.key}
                            style={{
                              marginBottom: 24,
                              padding: 16,
                              backgroundColor: "#f5f5f5",
                              borderRadius: 8,
                            }}
                          >
                            <h5 style={{ marginBottom: 8 }}>{passage.title}</h5>
                            {resolveImg(
                              passage.image_url || passage.passage_image_url
                            ) && (
                              <div style={{ marginBottom: 12 }}>
                                <img
                                  src={resolveImg(
                                    passage.image_url ||
                                      passage.passage_image_url
                                  )}
                                  alt="Passage"
                                  style={{
                                    maxWidth: "100%",
                                    borderRadius: 6,
                                    border: "1px solid #eee",
                                  }}
                                  onError={(e) => {
                                    e.target.style.display = "none";
                                  }}
                                />
                              </div>
                            )}
                            {passage.content && (
                              <div
                                style={{
                                  marginBottom: 16,
                                  padding: 12,
                                  backgroundColor: "white",
                                  borderRadius: 4,
                                  fontSize: 14,
                                  lineHeight: 1.6,
                                }}
                              >
                                {passage.content}
                              </div>
                            )}
                            {passage.questions.map((q) => (
                              <div
                                key={q.question_id}
                                style={{
                                  marginBottom: 12,
                                  padding: 12,
                                  backgroundColor: "white",
                                  borderRadius: 4,
                                }}
                              >
                                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", gap: 8, marginBottom: 8 }}>
                                  <div>
                                    <strong>Câu {q.order_in_test || q.source_question_number || q.question_id}: </strong>
                                    {q.question_text}
                                  </div>
                                  {!(testDetails.attempts_count > 0) && (
                                    <Popconfirm
                                      title="Gỡ câu hỏi khỏi đề này?"
                                      description="Chỉ xóa liên kết trong đề, câu hỏi vẫn giữ trong ngân hàng."
                                      onConfirm={() => handleRemoveQuestionFromTest(q.question_id)}
                                      okText="Gỡ"
                                      cancelText="Hủy"
                                    >
                                      <Button size="small" type="link" danger>
                                        Gỡ khỏi đề
                                      </Button>
                                    </Popconfirm>
                                  )}
                                </div>
                                <div style={{ marginLeft: 16, fontSize: 13 }}>
                                  {q.choices &&
                                    q.choices.map((choice) => (
                                      <div key={choice.choice_id}>
                                        {choice.choice_label}:{" "}
                                        {choice.choice_text}
                                      </div>
                                    ))}
                                  <div
                                    style={{
                                      marginTop: 8,
                                      color: "#1890ff",
                                      fontWeight: "bold",
                                    }}
                                  >
                                    Đáp án đúng:{" "}
                                    {q.correct_answer || "Không xác định"}
                                  </div>
                                </div>
                              </div>
                            ))}
                          </div>
                        ))}

                        {/* Render standalone questions (Part 5) */}
                        {standaloneQuestions.map((q) => (
                          <div
                            key={q.question_id}
                            style={{
                              marginBottom: 12,
                              padding: 12,
                              backgroundColor: "#f5f5f5",
                              borderRadius: 8,
                            }}
                          >
                            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", gap: 8, marginBottom: 8 }}>
                              <div>
                                <strong>Câu {q.order_in_test || q.source_question_number || q.question_id}: </strong>
                                {q.question_text}
                              </div>
                              {!(testDetails.attempts_count > 0) && (
                                <Popconfirm
                                  title="Gỡ câu hỏi khỏi đề này?"
                                  description="Chỉ xóa liên kết trong đề, câu hỏi vẫn giữ trong ngân hàng."
                                  onConfirm={() => handleRemoveQuestionFromTest(q.question_id)}
                                  okText="Gỡ"
                                  cancelText="Hủy"
                                >
                                  <Button size="small" type="link" danger>
                                    Gỡ khỏi đề
                                  </Button>
                                </Popconfirm>
                              )}
                            </div>
                            <div style={{ marginLeft: 16, fontSize: 13 }}>
                              {q.choices &&
                                q.choices.map((choice) => (
                                  <div key={choice.choice_id}>
                                    {choice.choice_label}: {choice.choice_text}
                                  </div>
                                ))}
                              <div
                                style={{
                                  marginTop: 8,
                                  color: "#1890ff",
                                  fontWeight: "bold",
                                }}
                              >
                                Đáp án đúng:{" "}
                                {q.correct_answer || "Không xác định"}
                              </div>
                            </div>
                          </div>
                        ))}
                      </div>
                    );
                  })()}
                </div>
              ) : (
                <div
                  style={{
                    textAlign: "center",
                    padding: "40px 0",
                    color: "#999",
                  }}
                >
                  Chưa có câu hỏi nào được gán cho đề luyện thi này
                </div>
              )}
            </div>
          </div>
        ) : null}
      </Modal>
    </div>
  );
};

export default Tests;




