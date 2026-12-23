// Trang quản lý câu hỏi Reading: tải danh sách, sửa, xóa và nhập câu hỏi.
import React, { useEffect, useState, useCallback } from "react";
import {
  AutoComplete,
  Table,
  Button,
  Input,
  Space,
  Card,
  Tag,
  message,
  Segmented,
  Tooltip,
  Modal,
  Alert,
  Form,
  Select,
} from "antd";
import {
  EditOutlined,
  DeleteOutlined,
  ReloadOutlined,
  PlusOutlined,
} from "@ant-design/icons";
import { questionsService } from "../services";
import { groupQuestionsByPassage, toUI } from "../utils/questionHelpers";
import { useQuestionImport } from "../hooks/useQuestionImport";
import QuickListeningImport from '../components/QuickListeningImport';
import PartTabContent from "../components/PartTabContent";
import Part6GroupList from '../components/Part6GroupList';
import Part7GroupList from '../components/Part7GroupList';
import PassageColumn from "../components/PassageColumn";
import EditGroupModal from "../components/EditGroupModal";
import "./Questions.css";
import api from "../services/api";

const API_BASE = api.defaults.baseURL.replace(/\/api$/, "");

const resolveImg = (url) => {
  if (!url) return "";
  if (/^https?:\/\//i.test(url)) return url;
  return `${API_BASE}/${url.replace(/^\//, "")}`;
};

const Questions = () => {
  const [sourceFilter, setSourceFilter] = useState();
  const [sourceOptions, setSourceOptions] = useState([]);
  const [importSource, setImportSource] = useState('');
  const [createSourceOpen, setCreateSourceOpen] = useState(false);
  const [sourceForm] = Form.useForm();
  const normalizeSource = value => String(value || '').trim().replace(/\s+/g, ' ');
  const [selectedIds, setSelectedIds] = useState([]);
  const [assignOpen, setAssignOpen] = useState(false);
  const [assignSource, setAssignSource] = useState('');
  const [assignBusy, setAssignBusy] = useState(false);
  const loadSources = async () => {
    try { const saved = await api.get('/admin/questions/source-sets'); setSourceOptions(previous => [...new Set([...saved, ...previous])].sort((a,b) => a.localeCompare(b,'vi'))); }
    catch(e) { message.error('Không thể tải danh sách bộ đề'); }
  };
  const [questions, setQuestions] = useState([]);
  const [loading, setLoading] = useState(false);
  const [searchText, setSearchText] = useState("");
  const [activeTab, setActiveTab] = useState("5");
  const [importResults, setImportResults] = useState({ 5: [], 6: [], 7: [] });
  const [importErrors, setImportErrors] = useState({ 5: [], 6: [], 7: [] });
  const [details, setDetails] = useState({});
  const [expandedRowKeys, setExpandedRowKeys] = useState([]);
  const [editingRecord, setEditingRecord] = useState(null);
  const [editingGroup, setEditingGroup] = useState(null);
  const [groupedQuestions, setGroupedQuestions] = useState([]);
  const [loadingChoices, setLoadingChoices] = useState({});
  const [refreshKey, setRefreshKey] = useState(0);
  const [deleteModalVisible, setDeleteModalVisible] = useState(false);
  const [deleteTarget, setDeleteTarget] = useState(null);
  const [pageError, setPageError] = useState(null);
  const [editForm] = Form.useForm();

  // Cập nhật kết quả và lỗi hiển thị sau khi nhập câu hỏi.
  const handleImportSuccess = useCallback((part, createdItems, errs) => {
    setImportResults((prev) => ({ ...prev, [part]: createdItems }));
    setImportErrors((prev) => ({ ...prev, [part]: errs }));
    setSearchText("");
    setTimeout(() => {
      setRefreshKey((prev) => prev + 1);
    }, 500);
    setTimeout(() => {
      setImportResults((prev) => ({ ...prev, [part]: [] }));
      setImportErrors((prev) => ({ ...prev, [part]: [] }));
    }, 5000);
  }, []);

  const {
    previewVisible,
    previewRows,
    previewErrors,
    previewPart,
    pendingFile,
    loading: importLoading,
    openPreview,
    doImport,
    setPreviewVisible,
    setPendingFile,
  } = useQuestionImport(handleImportSuccess);

  const errorColumns = [
    { title: "Dòng", dataIndex: "row", key: "row", width: 80 },
    { title: "File / sheet", key: "source", render: (_, r) => [r.file, r.sheet].filter(Boolean).join(" / ") },
{ title: "Cột", dataIndex: "column", key: "column" },
{ title: "Lý do", key: "reason", render: (_, r) => r.error || r.reason },
  ];

  // Đưa dữ liệu nhóm vào hộp thoại sửa; các thay đổi được giữ tạm ở trang này.
  const handleEditGroup = (group) => {
    // Kiểm tra xem nhóm có nằm trong bài thi không
    if (group.test_id) {
      Modal.error({
        title: "Không thể sửa nhóm",
        content: `Nhóm này đã nằm trong bài thi "${
          group.test_name || "N/A"
        }" (ID: ${group.test_id}). 
      
Vui lòng xóa nhóm khỏi bài thi trước khi sửa, hoặc xóa nhóm và import lại.`,
        okText: "Đã hiểu",
      });
      return; // Không cho phép sửa
    }

    // Kiểm tra xem có câu hỏi nào trong nhóm đã nằm trong bài thi không
    const hasTestId = group.questions?.some((q) => q.test_id);
    if (hasTestId) {
      Modal.error({
        title: "Không thể sửa nhóm",
        content: `Một số câu hỏi trong nhóm này đã nằm trong bài thi. 
      
Vui lòng xóa nhóm khỏi bài thi trước khi sửa, hoặc xóa nhóm và import lại.`,
        okText: "Đã hiểu",
      });
      return; // Không cho phép sửa
    }

    // Cho phép sửa nếu không có ràng buộc
    setEditingGroup(group);
  };

  const handleUpdateGroup = (updatedGroup) => {
    setEditingGroup(updatedGroup);
  };

  const handleUpdateQuestion = (index, updatedQuestion) => {
    const newQuestions = [...editingGroup.questions];
    newQuestions[index] = updatedQuestion;
    setEditingGroup({
      ...editingGroup,
      questions: newQuestions,
    });
  };

  const handleUpdateChoice = (questionId, choiceLabel, choiceText) => {
    const newDetails = { ...details };
    if (!newDetails[questionId]) newDetails[questionId] = {};
    if (!newDetails[questionId].choices) {
      newDetails[questionId].choices = [...details[questionId].choices];
    }
    const choiceIndex = newDetails[questionId].choices.findIndex(
      (c) => c.choice_label === choiceLabel
    );
    if (choiceIndex >= 0) {
      newDetails[questionId].choices[choiceIndex].choice_text = choiceText;
      setDetails(newDetails);
    }
  };

  // Ghép đoạn văn, câu hỏi và lựa chọn thành payload rồi gọi API lưu nhóm.
  const handleSaveGroup = async () => {
    if (!editingGroup || !editingGroup.passage_id) {
      message.error("Không tìm thấy thông tin nhóm");
      return;
    }

    try {
      setLoading(true);
      const payload = {
        title: editingGroup.passage_title,
        image_url: editingGroup.passage_image_url || null,
        difficulty_level: editingGroup.questions[0]?.difficulty || 2,
        questions: editingGroup.questions.map((q) => ({
          question_id: q.id,
          question_text: q.question_text,
          correct_answer: q.correct_answer,
          choices:
            details[q.id]?.choices?.map((c) => ({
              label: c.choice_label,
              text: c.choice_text,
            })) || [],
          explanation: q.explanation,
          difficulty_level: q.difficulty || 2,
        })),
      };

      await questionsService.updatePassageGroup(
        editingGroup.passage_id,
        payload
      );
      message.success("Cập nhật nhóm câu hỏi thành công");
      setEditingGroup(null);
      setDetails({});
      setRefreshKey(previous => previous + 1);
    } catch (error) {
      console.error(error);
      message.error("Cập nhật nhóm câu hỏi thất bại");
    } finally {
      setLoading(false);
    }
  };

  // Hỏi xác nhận trước khi xóa cả nhóm đoạn văn và câu hỏi liên quan.
  const handleDeleteGroup = (group, e) => {
    if (e) {
      e.preventDefault();
      e.stopPropagation();
    }
    if (!group) {
      message.error("Không tìm thấy thông tin nhóm");
      return;
    }
    setDeleteTarget(group);
    setDeleteModalVisible(true);
  };

  const confirmDeleteGroup = async () => {
    if (!deleteTarget) return;

    try {
      if (deleteTarget.passage_id) {
        await questionsService.deletePassageGroup(deleteTarget.passage_id);
        message.success(`Đã xóa nhóm ${deleteTarget.questions.length} câu hỏi`);
      } else {
        const deletePromises = deleteTarget.questions.map((q) =>
          questionsService.delete(q.id)
        );
        await Promise.all(deletePromises);
        message.success(`Đã xóa ${deleteTarget.questions.length} câu hỏi`);
      }
      setDeleteModalVisible(false);
      setDeleteTarget(null);
      setPageError(null);
      load();
    } catch (error) {
      const errorMsg =
        error.response?.data?.error ||
        error.message ||
        "Không thể xóa nhóm câu hỏi";
      setPageError(null);
      message.error(errorMsg);
    }
  };

  const handleEdit = async (record) => {
    // Kiểm tra xem câu hỏi có nằm trong bài thi không
    if (record.test_id) {
      Modal.error({
        title: "Không thể sửa câu hỏi",
        content: `Câu hỏi này đã nằm trong bài thi "${
          record.test_name || "N/A"
        }" (ID: ${record.test_id}). 
      
Vui lòng xóa câu hỏi khỏi bài thi trước khi sửa, hoặc xóa câu hỏi và import lại.`,
        okText: "Đã hiểu",
      });
      return; // Không cho phép sửa
    }

    try {
      // Load chi tiết câu hỏi (choices)
      const questionDetails = await questionsService.getById(record.id);
      const choices = questionDetails?.choices || [];

      // Set form values
      editForm.setFieldsValue({
        question_text: record.question_text || "",
        correct_answer: record.correct_answer || "",
        explanation: questionDetails?.explanation || "",
        choiceA: choices.find((c) => c.choice_label === "A")?.choice_text || "",
        choiceB: choices.find((c) => c.choice_label === "B")?.choice_text || "",
        choiceC: choices.find((c) => c.choice_label === "C")?.choice_text || "",
        choiceD: choices.find((c) => c.choice_label === "D")?.choice_text || "",
      });

      setEditingRecord(record);
    } catch (error) {
      message.error("Không thể tải chi tiết câu hỏi");
      console.error(error);
    }
  };

  // Kiểm tra dữ liệu form và gửi yêu cầu lưu câu hỏi đang sửa.
  const handleSaveQuestion = async () => {
    try {
      const values = await editForm.validateFields();

      if (!editingRecord) {
        message.error("Không tìm thấy câu hỏi cần sửa");
        return;
      }

      const choices = [
        { label: "A", text: values.choiceA },
        { label: "B", text: values.choiceB },
        { label: "C", text: values.choiceC },
        { label: "D", text: values.choiceD },
      ];

      const payload = {
        question_text: values.question_text,
        correct_answer: values.correct_answer,
        choices,
        explanation: values.explanation || null,
        // Part 5 không có hình ảnh
      };

      setLoading(true);
      await questionsService.update(editingRecord.id, payload);
      message.success("Cập nhật câu hỏi thành công");
      setEditingRecord(null);
      editForm.resetFields();
      load();
    } catch (error) {
      if (error?.errorFields) {
        // Validation errors
        return;
      }
      const errorMsg =
        error?.response?.data?.error ||
        error?.message ||
        "Cập nhật câu hỏi thất bại";
      const errorCode = error?.response?.data?.code;

      // Hiển thị lỗi chi tiết nếu có trong bài thi
      if (
        errorCode === "IN_TEST" ||
        errorMsg.includes("đang được sử dụng trong đề thi")
      ) {
        Modal.error({
          title: "Không thể sửa câu hỏi",
          content: errorMsg,
          okText: "Đã hiểu",
        });
      } else {
        message.error(errorMsg);
      }
      console.error(error);
    } finally {
      setLoading(false);
    }
  };

  const handleDelete = async (record) => {
    const questionId = record.id || record.question_id;
    if (!questionId) {
      message.error("Không tìm thấy ID câu hỏi");
      return;
    }
    try {
      await questionsService["delete"](questionId);
      message.success("Xóa câu hỏi thành công");
      setPageError(null);
      load();
    } catch (error) {
      const errorMsg =
        error?.response?.data?.error ||
        error?.message ||
        "Không thể xóa câu hỏi";
      setPageError(null);
      message.error(errorMsg);
    }
  };

  // Tải lựa chọn và lời giải cho từng câu khi mở chi tiết nhóm.
  const loadGroupDetails = async group => {
    const missing = group.questions.filter(question => !details[question.id]);
    if(!missing.length) return;
    setLoadingChoices(previous => ({...previous,...Object.fromEntries(missing.map(question=>[question.id,true]))}));
    const results = await Promise.allSettled(missing.map(async question => [question.id, await questionsService.getById(question.id)]));
    const loaded = Object.fromEntries(results.filter(result=>result.status==='fulfilled').map(result=>result.value));
    setDetails(previous => ({...previous,...loaded}));
    setLoadingChoices(previous => ({...previous,...Object.fromEntries(missing.map(question=>[question.id,false]))}));
    if(results.some(result=>result.status==='rejected')) {message.error('Chưa tải đủ lựa chọn. Bấm Tải lại lựa chọn để thử lại.');throw new Error('Incomplete group details');}
  };

  const getPassageColumns = () => [
    {
      title: "Đoạn văn và câu hỏi",
      key: "passage",
      render: (_, record) => (
        <PassageColumn
          record={record}
          onEditGroup={handleEditGroup}
          onDeleteGroup={handleDeleteGroup}
          details={details}
          loadingChoices={loadingChoices}
          resolveImg={resolveImg}
        />
      ),
    },
  ];

  // Đưa Excel Part 5 vào bước xem trước, chưa gửi lên server ở đây.
  const handleUpload = async (part, file) => {
    if (part === 5) {
      return openPreview(part, file);
    }
    return false;
  };

  // Gửi ZIP Part 7 và cập nhật danh sách câu đã nhập cùng lỗi backend trả về.
  const beforeUploadZipPart7 = async (part, file) => {
    try {
      setLoading(true);
      const res = await questionsService.importZipPart7(file);
      if (res.duplicate) { message.info('File này đã được nhập, không tạo bản sao.'); return false; }
      const createdItems = Array.isArray(res?.items) ? res.items : [];
      const errs = Array.isArray(res?.errors) ? res.errors : [];
      setImportResults((prev) => ({ ...prev, 7: createdItems }));
      setImportErrors((prev) => ({ ...prev, 7: errs }));
      message.success(
        `Import ZIP Part 7 thành công: ${res?.created || createdItems.length}/${
          res?.total || createdItems.length
        }`
      );
      setRefreshKey((prev) => prev + 1);
    } catch (e) {
      setImportResults((prev) => ({ ...prev, 7: [] }));
      setImportErrors((prev) => ({ ...prev, 7: e.response?.data?.errors || [] }));
      message.error(`Import ZIP Part 7 thất bại: ${e.message || "Unknown"}`);
    } finally {
      setLoading(false);
    }
    return false;
  };

  const downloadZipPart7 = () => {
    const a = document.createElement("a");
    a.href = "/templates/toeic_part7_sample.zip?v=20260926-3";
    a.download = "toeic_part7_sample.zip";
    document.body.appendChild(a);
    a.click();
    a.remove();
  };

  // Gọi API theo bộ lọc rồi gom các câu dùng chung đoạn văn để hiển thị.
  const load = useCallback(async () => {
    try {
      setLoading(true);
      const params = {};
      if (searchText && activeTab !== "7") params.search = searchText;
      params.part_number = Number(activeTab);
      if(['5','6','7'].includes(activeTab) && sourceFilter) params.source_set = sourceFilter;

      const data = await questionsService.getAll({
        ...params,
        _t: Date.now(),
        limit: 100,
      });

      const mappedQuestions = Array.isArray(data) ? data.map(toUI) : [];
      setQuestions(mappedQuestions);
      setSelectedIds([]);

      if (activeTab === "6" || activeTab === "7") {
        const grouped = groupQuestionsByPassage(mappedQuestions);
        const query = searchText.trim().toLocaleLowerCase('vi');
        setGroupedQuestions(activeTab === '7' && query ? grouped.filter(group => [
          group.source_set, group.passage_title, group.passage_content,
          ...group.questions.map(q => `${q.source_question_number || q.order_in_test || ''} ${q.question_text || ''}`),
        ].join(' ').toLocaleLowerCase('vi').includes(query)) : grouped);
      } else {
        setGroupedQuestions([]);
      }
    } catch (e) {
      message.error("Không thể tải danh sách câu hỏi");
    } finally {
      setLoading(false);
    }
  }, [searchText, activeTab, sourceFilter]);

  useEffect(() => {
    load();
  }, [activeTab, load, refreshKey]);

  // Đổi Part thì xóa dữ liệu chi tiết đang giữ từ tab trước.
  useEffect(() => {
    setDetails({});
    setGroupedQuestions([]);
    setQuestions([]);
    setExpandedRowKeys([]);
  }, [activeTab]);

  const columns = [
    {
      title: "Câu hỏi",
      dataIndex: "question_text",
      key: "question_text",
      render: (text) => <div className="reading-question-summary" title={text}>{text || "Chưa có nội dung"}</div>,
      sorter: (a, b) =>
        (a.question_text || "").localeCompare(b.question_text || ""),
    },
    {
      title: "Bộ đề nguồn",
      width: 200,
      dataIndex: "source_set",
      key: "source_set",
      render: name => name || <span className="reading-unassigned">Chưa phân bộ</span>,
    },
    {
      title: "Đề thi",
      width: 180,
      dataIndex: "test_name",
      key: "test_name",
      ellipsis: true,
      render: (name) => name || <span className="reading-unassigned">Chưa gán</span>,
      sorter: (a, b) => (a.test_name || "").localeCompare(b.test_name || ""),
    },
    {
      title: "Thao tác",
      key: "action",
      width: 120,
      align: "center",
      render: (_, record) => {
        const hasTestId = record.test_id;
        const disabledTooltip = hasTestId
          ? `Không thể sửa: Câu hỏi đã nằm trong bài thi "${
              record.test_name || "N/A"
            }"`
          : "";

        return (
          <Space size={4}>
            <Tooltip title={hasTestId ? disabledTooltip : "Sửa câu hỏi"}>
              <span>
                <Button size="small" type="text" icon={<EditOutlined />} aria-label="Sửa câu hỏi"
                  disabled={Boolean(hasTestId)} onClick={() => handleEdit(record)} />
              </span>
            </Tooltip>
            <Tooltip title="Xóa câu hỏi">
              <Button size="small" type="text" danger icon={<DeleteOutlined />} aria-label="Xóa câu hỏi"
                onClick={() => handleDelete(record)} />
            </Tooltip>
          </Space>
        );
      },
    },
  ];

  return (
    <div className="reading-bank">
      <Card>
        {pageError && (
          <Alert
            type="error"
            message={pageError}
            showIcon
            closable
            onClose={() => setPageError(null)}
            style={{ marginBottom: 16 }}
          />
        )}
        {['5','6','7'].includes(activeTab) && <Space wrap className="data-toolbar">
          <span className="muted">Bộ đề nguồn</span>
          <Select allowClear showSearch value={sourceFilter} onChange={setSourceFilter} onOpenChange={open => { if(open) loadSources(); }} placeholder="Tất cả bộ đề" style={{ width: 280, maxWidth: 'calc(100vw - 100px)' }} options={sourceOptions.map(value=>({value,label:value}))} />
          {activeTab === "5" && <Button disabled={!selectedIds.length} onClick={() => { setAssignOpen(true); loadSources(); }}>Gán bộ đề ({selectedIds.length})</Button>}
        </Space>}
        <div className="reading-toolbar">
          <Segmented aria-label="Chọn phần Reading" value={activeTab} onChange={setActiveTab}
            options={[5, 6, 7].map(part => ({ label: `Part ${part}`, value: String(part) }))} />
          <Input.Search className="reading-search" placeholder={activeTab === "6" ? "Tìm số câu, đoạn văn hoặc bộ đề…" : "Tìm nội dung câu hỏi…"} allowClear
            value={searchText} onChange={(event) => setSearchText(event.target.value)} onSearch={() => load()} />
          <Tooltip title="Làm mới danh sách">
            <Button icon={<ReloadOutlined />} aria-label="Làm mới danh sách" onClick={() => {
              setSearchText("");
              setExpandedRowKeys([]);
              setRefreshKey(prev => prev + 1);
            }} />
          </Tooltip>
          {["6", "7"].includes(activeTab) ? <div className="reading-import"><QuickListeningImport part={Number(activeTab)} onSuccess={() => { setRefreshKey(prev => prev + 1); }} /></div> : <PartTabContent key={activeTab} part={Number(activeTab)}
            importErrors={importErrors[activeTab]} importResults={importResults[activeTab]}
            onUpload={activeTab === "5" ? handleUpload : beforeUploadZipPart7}
            onDownloadZip={downloadZipPart7}
            errorColumns={errorColumns} />}
        </div>

        <Modal
          title={`Kiểm tra file trước khi nhập Part ${previewPart}`}
          open={previewVisible}
          onCancel={() => {
            setPreviewVisible(false);
            setPendingFile(null);
          }}
          footer={[
            <Button
              key="cancel"
              onClick={() => {
                setPreviewVisible(false);
                setPendingFile(null);
              }}
            >
              Hủy
            </Button>,
            <Button
              key="import"
              type="primary"
              onClick={() => doImport(importSource)}
              disabled={importLoading || !importSource.trim() || previewErrors.length > 0 || previewRows.length === 0}
              loading={importLoading}
            >
              Import
            </Button>,
          ]}
          width={900}
        >
          <div style={{ marginBottom: 16 }}>
            <label htmlFor="reading-import-source">Bộ đề nguồn *</label>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginTop: 8 }}>
              <AutoComplete id="reading-import-source" value={importSource} onChange={setImportSource} onFocus={loadSources} disabled={importLoading} options={sourceOptions.map(value=>({value}))} filterOption={(input,option)=>option.value.toLowerCase().includes(input.toLowerCase())} placeholder="Chọn bộ có sẵn hoặc nhập tên mới, ví dụ ETS 2024 · Test 8" style={{ flex: '1 1 260px', minWidth: 0 }} />
              <Button icon={<PlusOutlined />} disabled={importLoading} onClick={() => { sourceForm.setFieldsValue({name: importSource}); setCreateSourceOpen(true); }}>Tạo bộ đề nguồn</Button>
            </div>
          </div>
          {previewRows.length > 0 && (
            <Card
              size="small"
              title={`Câu hỏi hợp lệ (${previewRows.length})`}
              style={{ marginBottom: 12 }}
            >
              <div style={{ color: "#52c41a" }}>
                Đã tìm thấy {previewRows.length} câu hỏi hợp lệ trong file
              </div>
              <Table
                size="small"
                rowKey="row"
                columns={[
                  { title: 'Dòng Excel', dataIndex: 'row', width: 100 },
                  { title: 'Câu hỏi', dataIndex: 'question_text' },
                ]}
                dataSource={previewRows}
                pagination={{ pageSize: 10, showTotal: total => `${total} câu hợp lệ` }}
                scroll={{ y: 280 }}
              />
            </Card>
          )}
          {previewErrors.length > 0 && (
            <Card
              size="small"
              title={`Lỗi phát hiện (${previewErrors.length})`}
            >
              <Table
                size="small"
                columns={errorColumns}
                dataSource={previewErrors}
                pagination={{ pageSize: 10 }}
                scroll={{ y: 280 }}
                rowKey={(r, index) => `${r.row}-${r.reason || r.message}-${index}`}
              />
            </Card>
          )}
        </Modal>

        <EditGroupModal
          editingGroup={editingGroup}
          visible={editingGroup !== null}
          onCancel={() => setEditingGroup(null)}
          onSave={handleSaveGroup}
          details={details}
          onUpdateGroup={handleUpdateGroup}
          onUpdateQuestion={handleUpdateQuestion}
          onUpdateChoice={handleUpdateChoice}
        />

        {activeTab === "6" ? <Part6GroupList key={refreshKey}
          groups={groupedQuestions} loading={loading} details={details} loadingChoices={loadingChoices}
          resolveImg={resolveImg} onLoadDetails={loadGroupDetails} onEdit={handleEditGroup} onDelete={handleDeleteGroup}
        /> : activeTab === "7" ? <Part7GroupList key={`${refreshKey}-${sourceFilter || 'all'}-${searchText}`}
          groups={groupedQuestions} loading={loading} details={details} loadingChoices={loadingChoices}
          resolveImg={resolveImg} onLoadDetails={loadGroupDetails} onEdit={handleEditGroup} onDelete={handleDeleteGroup}
        /> : <Table
          rowSelection={activeTab === "5" ? { selectedRowKeys: selectedIds, onChange: setSelectedIds } : undefined}
          className="reading-question-table"
          size="small"
          tableLayout="fixed"
          scroll={{ x: activeTab === "5" ? 1000 : 680 }}
          expandedRowKeys={expandedRowKeys}
          onChange={() => setExpandedRowKeys([])}
          columns={
            activeTab === "6" || activeTab === "7"
              ? getPassageColumns()
              : columns
          }
          dataSource={
            activeTab === "6" || activeTab === "7"
              ? groupedQuestions
              : questions
          }
          rowKey={(record) =>
            activeTab === "6" || activeTab === "7"
              ? `passage-${record.passage_title || "no-title"}-${(
                  record.passage_content || ""
                ).substring(0, 50)}`
              : record.id
          }
          loading={loading}
          expandedRowRender={
            activeTab === "6" || activeTab === "7"
              ? null
              : (record) => {
                  const d = details[record.id];
                  const hasPassage = Boolean(
                    record.passage_title || record.passage_content
                  );
                  const correctAnswer = d?.correct_answer || record.correct_answer;
                  return (
                    <div className="reading-question-detail">
                      <div className="reading-detail-heading">
                        <strong>{record.question_text}</strong>
                        <Tag color="green">Đáp án đúng: {correctAnswer || "—"}</Tag>
                      </div>
                      {hasPassage && <div className="reading-detail-passage">
                        <strong>{record.passage_title || "Đoạn văn"}</strong>
                        <div>{record.passage_content}</div>
                      </div>}
                      {(record.passage_image_url || record.image_url) && <img className="reading-detail-image"
                        src={resolveImg(record.passage_image_url || record.image_url)} alt="Hình minh họa câu hỏi" />}
                      {loadingChoices[record.id] && <span>Đang tải đáp án…</span>}
                      {Array.isArray(d?.choices) && <div className="reading-answer-grid">
                        {d.choices.map(choice => <div key={choice.choice_label}
                          className={`reading-answer${choice.choice_label === correctAnswer ? " is-correct" : ""}`}>
                          <span className="reading-answer-label">{choice.choice_label}</span>
                          <span>{choice.choice_text}</span>
                        </div>)}
                      </div>}
                      {d?.explanation && <div className="reading-explanation"><strong>Giải thích:</strong> {d.explanation}</div>}
                    </div>
                  );
                }
          }
          onExpand={async (expanded, record) => {
            setExpandedRowKeys(expanded ? [record.id] : []);
            if (expanded && !details[record.id]) {
              setLoadingChoices(prev => ({ ...prev, [record.id]: true }));
              try {
                const data = await questionsService.getById(record.id);
                setDetails((prev) => ({ ...prev, [record.id]: data }));
              } catch (error) {
                message.error("Không thể tải đáp án. Hãy đóng và mở lại câu hỏi.");
              } finally {
                setLoadingChoices(prev => ({ ...prev, [record.id]: false }));
              }
            }
          }}
          pagination={{
            showSizeChanger: true,
            showQuickJumper: true,
            showTotal: (total, range) =>
              `${range[0]}-${range[1]} của ${total} câu hỏi`,
          }}
          defaultSortOrder={[{ field: "id", order: "descend" }]}
        />}
      </Card>

      <Modal title="Gán bộ đề nguồn" open={assignOpen} onCancel={() => { if(!assignBusy) setAssignOpen(false); }} okText="Gán bộ đề" cancelText="Hủy" confirmLoading={assignBusy} okButtonProps={{disabled:!assignSource.trim()}} onOk={async () => {
        setAssignBusy(true);
        try { await api.post('/admin/questions/source-sets/assign',{question_ids:selectedIds,source_set:assignSource}); setAssignOpen(false); setSelectedIds([]); message.success('Đã gán bộ đề nguồn'); await load(); }
        catch(e) { message.error(e.message); } finally {setAssignBusy(false);}
      }}><p>Gán bộ đề nguồn cho {selectedIds.length} câu đã chọn. Đề luyện thi hiện tại được giữ nguyên.</p><AutoComplete value={assignSource} onChange={setAssignSource} options={sourceOptions.map(value=>({value}))} placeholder="Chọn hoặc nhập tên bộ đề" style={{width:'100%'}} /></Modal>
      <Modal
        title="Xác nhận xóa nhóm"
        open={deleteModalVisible}
        onOk={confirmDeleteGroup}
        onCancel={() => {
          setDeleteModalVisible(false);
          setDeleteTarget(null);
        }}
        okText="Xóa"
        okType="danger"
        cancelText="Hủy"
      >
        {deleteTarget && (
          <p>
            Bạn có chắc chắn muốn xóa nhóm{" "}
            <strong>{deleteTarget.questions?.length || 0}</strong> câu hỏi
            không?
          </p>
        )}
      </Modal>

      <Modal
        title="Sửa câu hỏi Part 5"
        open={editingRecord !== null}
        onCancel={() => {
          setEditingRecord(null);
          editForm.resetFields();
        }}
        onOk={handleSaveQuestion}
        width={700}
        okText="Lưu"
        cancelText="Hủy"
        confirmLoading={loading}
      >
        {editingRecord && (
          <Form form={editForm} layout="vertical">
            <Form.Item
              name="question_text"
              label="Nội dung câu hỏi"
              rules={[
                { required: true, message: "Vui lòng nhập nội dung câu hỏi" },
              ]}
            >
              <Input.TextArea rows={3} placeholder="Nhập nội dung câu hỏi" />
            </Form.Item>

            <Form.Item
              name="correct_answer"
              label="Đáp án đúng"
              rules={[{ required: true, message: "Vui lòng chọn đáp án đúng" }]}
            >
              <Select placeholder="Chọn đáp án đúng">
                <Select.Option value="A">A</Select.Option>
                <Select.Option value="B">B</Select.Option>
                <Select.Option value="C">C</Select.Option>
                <Select.Option value="D">D</Select.Option>
              </Select>
            </Form.Item>

            <Form.Item
              name="choiceA"
              label="Phương án A"
              rules={[{ required: true, message: "Vui lòng nhập phương án A" }]}
            >
              <Input placeholder="Nhập phương án A" />
            </Form.Item>

            <Form.Item
              name="choiceB"
              label="Phương án B"
              rules={[{ required: true, message: "Vui lòng nhập phương án B" }]}
            >
              <Input placeholder="Nhập phương án B" />
            </Form.Item>

            <Form.Item
              name="choiceC"
              label="Phương án C"
              rules={[{ required: true, message: "Vui lòng nhập phương án C" }]}
            >
              <Input placeholder="Nhập phương án C" />
            </Form.Item>

            <Form.Item
              name="choiceD"
              label="Phương án D"
              rules={[{ required: true, message: "Vui lòng nhập phương án D" }]}
            >
              <Input placeholder="Nhập phương án D" />
            </Form.Item>

            <Form.Item name="explanation" label="Giải thích">
              <Input.TextArea
                rows={2}
                placeholder="Nhập giải thích (tùy chọn)"
              />
            </Form.Item>

          </Form>
        )}
      </Modal>
      <Modal title="Tạo bộ đề nguồn" open={createSourceOpen} okText="Tạo và chọn" cancelText="Hủy" onOk={() => sourceForm.submit()} onCancel={() => { setCreateSourceOpen(false); sourceForm.resetFields(); }}>
        <Form form={sourceForm} layout="vertical" onFinish={({name}) => {
          const value = normalizeSource(name);
          setSourceOptions(previous => [...previous, value].sort((a,b) => a.localeCompare(b,'vi')));
          setImportSource(value);
          setCreateSourceOpen(false);
          sourceForm.resetFields();
        }}>
          <Form.Item name="name" label="Tên bộ đề nguồn" rules={[{validator: (_, value) => {
            const name = normalizeSource(value);
            if (!name) return Promise.reject(new Error('Vui lòng nhập tên bộ đề nguồn.'));
            if (name.length > 150) return Promise.reject(new Error('Tên bộ đề tối đa 150 ký tự.'));
            if (sourceOptions.some(source => normalizeSource(source).toLocaleLowerCase() === name.toLocaleLowerCase())) return Promise.reject(new Error('Bộ đề này đã có. Hãy chọn trong danh sách bộ đề nguồn.'));
            return Promise.resolve();
          }}]}>
            <Input autoFocus maxLength={150} placeholder="Ví dụ: ETS 2026 - Test 9" onPressEnter={event => { event.preventDefault(); sourceForm.submit(); }} />
          </Form.Item>
          <p>Bộ đề mới sẽ được chọn ngay và được lưu khi bạn nhập câu hỏi.</p>
        </Form>
      </Modal>
    </div>
  );
};

export default Questions;





