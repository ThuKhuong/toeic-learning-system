import React, { useEffect, useState } from "react";
import {
  Table,
  Button,
  Input,
  Select,
  Space,
  Tag,
  Modal,
  Form,
  Popconfirm,
  message,
  Card,
  Row,
  Col,
  Tooltip,
  Upload,
  Alert,
} from "antd";
import {
  PlusOutlined,
  EditOutlined,
  DeleteOutlined,
  SearchOutlined,
  FolderOutlined,
  UploadOutlined,
  DownloadOutlined,
  InboxOutlined,
} from "@ant-design/icons";
import * as XLSX from "xlsx";
import api from "../services/api";

export default function Vocabulary() {
  const [words, setWords] = useState([]);
  const [topics, setTopics] = useState([]);
  const [loading, setLoading] = useState(false);
  const [searchQuery, setSearchQuery] = useState("");
  const [selectedTopicId, setSelectedTopicId] = useState(undefined);

  const [wordModalOpen, setWordModalOpen] = useState(false);
  const [editingWord, setEditingWord] = useState(null);
  const [savingWord, setSavingWord] = useState(false);
  const [wordForm] = Form.useForm();

  const [topicModalOpen, setTopicModalOpen] = useState(false);
  const [editingTopic, setEditingTopic] = useState(null);
  const [savingTopic, setSavingTopic] = useState(false);
  const [topicForm] = Form.useForm();

  const [importModalOpen, setImportModalOpen] = useState(false);
  const [importRows, setImportRows] = useState([]);
  const [importErrors, setImportErrors] = useState([]);
  const [importFileName, setImportFileName] = useState("");
  const [importDefaultTopicId, setImportDefaultTopicId] = useState(undefined);
  const [importing, setImporting] = useState(false);

  const loadData = async () => {
    setLoading(true);
    try {
      const [wordsRes, topicsRes] = await Promise.all([
        api.get("/admin/vocabulary"),
        api.get("/admin/vocabulary/topics"),
      ]);
      setWords(wordsRes?.data || []);
      setTopics(topicsRes?.data || []);
    } catch (err) {
      message.error(err.message || "Không tải được kho từ vựng hệ thống.");
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadData();
  }, []);

  const filteredWords = words.filter((item) => {
    if (
      selectedTopicId !== undefined &&
      Number(item.topic_id) !== Number(selectedTopicId)
    ) {
      return false;
    }
    if (!searchQuery.trim()) return true;
    const q = searchQuery.trim().toLowerCase();
    return (
      (item.word || "").toLowerCase().includes(q) ||
      (item.meaning_vi || "").toLowerCase().includes(q) ||
      (item.topic_name || "").toLowerCase().includes(q)
    );
  });

  const openAddWord = () => {
    setEditingWord(null);
    wordForm.resetFields();
    if (selectedTopicId !== undefined) {
      wordForm.setFieldsValue({ topic_id: selectedTopicId });
    }
    setWordModalOpen(true);
  };

  const openEditWord = (record) => {
    setEditingWord(record);
    wordForm.setFieldsValue({
      word: record.word,
      meaning_vi: record.meaning_vi,
      pronunciation: record.pronunciation,
      part_of_speech: record.part_of_speech,
      topic_id: record.topic_id ?? undefined,
      example_sentence: record.example_sentence,
      example_translation: record.example_translation,
    });
    setWordModalOpen(true);
  };

  const handleSaveWord = async () => {
    try {
      const values = await wordForm.validateFields();
      setSavingWord(true);
      const payload = {
        ...values,
        topic_id: values.topic_id ?? null,
      };
      if (editingWord) {
        await api.put(`/admin/vocabulary/${editingWord.vocab_id}`, payload);
        message.success("Đã cập nhật từ vựng hệ thống.");
      } else {
        await api.post("/admin/vocabulary", payload);
        message.success("Đã thêm từ mới vào kho từ điển hệ thống.");
      }
      setWordModalOpen(false);
      await loadData();
    } catch (err) {
      if (err?.errorFields) return;
      message.error(err.message || "Không lưu được từ vựng.");
    } finally {
      setSavingWord(false);
    }
  };

  const handleDeleteWord = async (vocabId) => {
    try {
      await api.delete(`/admin/vocabulary/${vocabId}`);
      message.success("Đã ẩn từ khỏi kho hệ thống.");
      await loadData();
    } catch (err) {
      message.error(err.message || "Không xóa được từ vựng.");
    }
  };

  const handleSaveTopic = async () => {
    try {
      const values = await topicForm.validateFields();
      setSavingTopic(true);
      if (editingTopic) {
        await api.put(
          `/admin/vocabulary/topics/${editingTopic.topic_id}`,
          values,
        );
        message.success("Đã cập nhật chủ đề.");
      } else {
        await api.post("/admin/vocabulary/topics", values);
        message.success("Đã thêm chủ đề mới.");
      }
      setEditingTopic(null);
      topicForm.resetFields();
      await loadData();
    } catch (err) {
      if (err?.errorFields) return;
      message.error(err.message || "Không lưu được chủ đề.");
    } finally {
      setSavingTopic(false);
    }
  };

  const handleDeleteTopic = async (topicId) => {
    try {
      await api.delete(`/admin/vocabulary/topics/${topicId}`);
      message.success("Đã xóa chủ đề.");
      if (selectedTopicId === topicId) setSelectedTopicId(undefined);
      await loadData();
    } catch (err) {
      message.error(err.message || "Không xóa được chủ đề.");
    }
  };

  const downloadExcelTemplate = () => {
    const sampleData = [
      {
        word: "negotiate",
        part_of_speech: "verb",
        pronunciation: "/nɪˈɡoʊ.ʃi.eɪt/",
        meaning_vi: "đàm phán, thương lượng",
        topic_name: "Business",
        example_sentence: "We need to negotiate a better contract.",
        example_translation: "Chúng ta cần đàm phán một hợp đồng tốt hơn.",
      },
      {
        word: "itinerary",
        part_of_speech: "noun",
        pronunciation: "/aɪˈtɪn.ə.rer.i/",
        meaning_vi: "lịch trình chuyến đi",
        topic_name: "Travel",
        example_sentence: "The tour guide sent us the updated itinerary.",
        example_translation: "Hướng dẫn viên đã gửi cho chúng tôi lịch trình cập nhật.",
      },
    ];
    const ws = XLSX.utils.json_to_sheet(sampleData);
    ws["!cols"] = [
      { wch: 18 },
      { wch: 14 },
      { wch: 18 },
      { wch: 28 },
      { wch: 18 },
      { wch: 42 },
      { wch: 42 },
    ];
    const wb = XLSX.utils.book_new();
    XLSX.utils.book_append_sheet(wb, ws, "Vocabulary");
    XLSX.writeFile(wb, "mau_import_tu_vung_toeic.xlsx");
  };

  const pickField = (row, keys) => {
    for (const k of Object.keys(row)) {
      const normalized = k.trim().toLowerCase().replace(/[\s_-]+/g, "_");
      if (keys.includes(normalized)) {
        const val = row[k];
        return val == null ? "" : String(val).trim();
      }
    }
    return "";
  };

  const handleParseExcel = async (file) => {
    try {
      const buffer = await file.arrayBuffer();
      const wb = XLSX.read(buffer, { type: "array" });
      const firstSheet = wb.SheetNames[0];
      if (!firstSheet) {
        message.error("File Excel không có dữ liệu.");
        return false;
      }
      const rawRows = XLSX.utils.sheet_to_json(wb.Sheets[firstSheet], {
        defval: "",
      });
      if (!rawRows.length) {
        message.error("Sheet đầu tiên không có dòng dữ liệu nào.");
        return false;
      }

      const valid = [];
      const errs = [];

      rawRows.forEach((raw, idx) => {
        const rowNum = idx + 2;
        const word = pickField(raw, [
          "word",
          "tu_vung",
          "từ_vựng",
          "tu_tieng_anh",
          "từ_tiếng_anh",
          "vocabulary",
        ]);
        const meaning_vi = pickField(raw, [
          "meaning_vi",
          "meaning",
          "nghia_tieng_viet",
          "nghĩa_tiếng_việt",
          "nghia",
          "nghĩa",
        ]);
        const pronunciation = pickField(raw, [
          "pronunciation",
          "ipa",
          "phien_am",
          "phiên_âm",
          "phien_am_ipa",
        ]);
        const part_of_speech = pickField(raw, [
          "part_of_speech",
          "pos",
          "tu_loai",
          "từ_loại",
          "loai_tu",
        ]);
        const topic_name = pickField(raw, [
          "topic_name",
          "topic",
          "chu_de",
          "chủ_đề",
          "chu_de_toeic",
          "chủ_đề_toeic",
        ]);
        const example_sentence = pickField(raw, [
          "example_sentence",
          "example",
          "cau_vi_du",
          "câu_ví_dụ",
          "vi_du",
          "ví_dụ",
        ]);
        const example_translation = pickField(raw, [
          "example_translation",
          "translation",
          "dich_cau_vi_du",
          "dịch_câu_ví_dụ",
          "dich_vi_du",
          "dịch_ví_dụ",
        ]);

        if (!word && !meaning_vi) return;
        if (!word || !meaning_vi) {
          errs.push(
            `Dòng ${rowNum}: Thiếu ${!word ? "từ tiếng Anh (word)" : "nghĩa tiếng Việt (meaning_vi)"}.`,
          );
          return;
        }
        valid.push({
          key: rowNum,
          word,
          meaning_vi,
          pronunciation: pronunciation || null,
          part_of_speech: part_of_speech || null,
          topic_name: topic_name || null,
          example_sentence: example_sentence || null,
          example_translation: example_translation || null,
        });
      });

      setImportFileName(file.name);
      setImportRows(valid);
      setImportErrors(errs);
      if (!valid.length && !errs.length) {
        message.warning("Không tìm thấy dòng từ vựng hợp lệ trong file.");
      }
    } catch (err) {
      message.error(err.message || "Không đọc được file Excel.");
    }
    return false;
  };

  const handleConfirmImport = async () => {
    if (!importRows.length) {
      message.warning("Chưa có dữ liệu từ vựng hợp lệ để import.");
      return;
    }
    setImporting(true);
    try {
      const res = await api.post("/admin/vocabulary/import", {
        items: importRows,
        default_topic_id: importDefaultTopicId ?? null,
      });
      message.success(
        `Đã import thành công ${res.total || importRows.length} từ vựng (${res.created ?? 0} từ mới, ${res.updated ?? 0} cập nhật).`,
      );
      setImportModalOpen(false);
      setImportRows([]);
      setImportErrors([]);
      setImportFileName("");
      await loadData();
    } catch (err) {
      message.error(err.message || "Import từ vựng thất bại.");
    } finally {
      setImporting(false);
    }
  };

  const columns = [
    {
      title: "Từ vựng",
      dataIndex: "word",
      key: "word",
      width: 200,
      render: (text, record) => (
        <div>
          <strong style={{ fontSize: 15, color: "#111827" }}>{text}</strong>
          {record.pronunciation && (
            <div style={{ fontSize: 12, color: "#6b7280" }}>
              {record.pronunciation}
            </div>
          )}
        </div>
      ),
    },
    {
      title: "Từ loại",
      dataIndex: "part_of_speech",
      key: "part_of_speech",
      width: 110,
      render: (val) => (val ? <Tag>{val}</Tag> : "—"),
    },
    {
      title: "Chủ đề TOEIC",
      dataIndex: "topic_name",
      key: "topic_name",
      width: 150,
      render: (val) =>
        val ? <Tag color="cyan">{val}</Tag> : <Tag>Chưa phân loại</Tag>,
    },
    {
      title: "Nghĩa tiếng Việt",
      dataIndex: "meaning_vi",
      key: "meaning_vi",
      width: 220,
      render: (text) => <span style={{ fontWeight: 500 }}>{text}</span>,
    },
    {
      title: "Câu ví dụ",
      dataIndex: "example_sentence",
      key: "example_sentence",
      render: (text, record) =>
        text ? (
          <div style={{ fontSize: 13 }}>
            <div>{text}</div>
            {record.example_translation && (
              <div style={{ color: "#6b7280", fontSize: 12, marginTop: 2 }}>
                {record.example_translation}
              </div>
            )}
          </div>
        ) : (
          "—"
        ),
    },
    {
      title: "Thao tác",
      key: "actions",
      width: 96,
      align: "right",
      render: (_, record) => (
        <Space size={4}>
          <Tooltip title="Sửa từ vựng">
            <Button
              size="small"
              type="text"
              icon={<EditOutlined />}
              aria-label="Sửa từ vựng"
              onClick={() => openEditWord(record)}
            />
          </Tooltip>
          <Popconfirm
            title={`Ẩn từ "${record.word}" khỏi kho hệ thống?`}
            onConfirm={() => handleDeleteWord(record.vocab_id)}
            okText="Xóa"
            cancelText="Hủy"
          >
            <Tooltip title="Xóa từ vựng">
              <Button
                size="small"
                type="text"
                danger
                icon={<DeleteOutlined />}
                aria-label="Xóa từ vựng"
              />
            </Tooltip>
          </Popconfirm>
        </Space>
      ),
    },
  ];

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 14 }}>
      <Card size="small">
        <div
          style={{
            display: "flex",
            flexWrap: "wrap",
            gap: 12,
            justifyContent: "space-between",
            alignItems: "center",
            marginBottom: 14,
          }}
        >
          <Space wrap>
            <Input
              allowClear
              prefix={<SearchOutlined />}
              placeholder="Tìm từ hoặc nghĩa tiếng Việt..."
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              style={{ width: 260 }}
            />
            <Select
              allowClear
              placeholder="Tất cả chủ đề"
              value={selectedTopicId}
              onChange={(val) => setSelectedTopicId(val)}
              style={{ width: 200 }}
              options={topics.map((t) => ({
                value: t.topic_id,
                label: `${t.topic_name} (${t.word_count})`,
              }))}
            />
            <span className="muted">
              {words.length} từ · {topics.length} chủ đề
            </span>
          </Space>
          <Space wrap>
            <Button
              icon={<FolderOutlined />}
              onClick={() => {
                setEditingTopic(null);
                topicForm.resetFields();
                setTopicModalOpen(true);
              }}
            >
              Chủ đề ({topics.length})
            </Button>
            <Button
              icon={<UploadOutlined />}
              onClick={() => {
                setImportRows([]);
                setImportErrors([]);
                setImportFileName("");
                setImportDefaultTopicId(selectedTopicId);
                setImportModalOpen(true);
              }}
            >
              Import Excel
            </Button>
            <Button
              type="primary"
              icon={<PlusOutlined />}
              onClick={openAddWord}
            >
              Thêm từ
            </Button>
          </Space>
        </div>

        <Table
          rowKey="vocab_id"
          loading={loading}
          columns={columns}
          dataSource={filteredWords}
          pagination={{ pageSize: 12, showSizeChanger: false }}
          size="middle"
        />
      </Card>

      <Modal
        title={editingWord ? "Sửa từ vựng hệ thống" : "Thêm từ vào kho hệ thống"}
        open={wordModalOpen}
        onCancel={() => setWordModalOpen(false)}
        onOk={handleSaveWord}
        confirmLoading={savingWord}
        okText="Lưu từ vựng"
        cancelText="Hủy"
        width={600}
      >
        <Form form={wordForm} layout="vertical">
          <Row gutter={12}>
            <Col span={12}>
              <Form.Item
                name="word"
                label="Từ tiếng Anh"
                rules={[{ required: true, message: "Vui lòng nhập từ tiếng Anh" }]}
              >
                <Input placeholder="Ví dụ: contract" />
              </Form.Item>
            </Col>
            <Col span={12}>
              <Form.Item name="topic_id" label="Chủ đề TOEIC">
                <Select
                  allowClear
                  placeholder="Chọn chủ đề"
                  options={topics.map((t) => ({
                    value: t.topic_id,
                    label: t.topic_name,
                  }))}
                />
              </Form.Item>
            </Col>
          </Row>
          <Row gutter={12}>
            <Col span={12}>
              <Form.Item name="pronunciation" label="Phiên âm IPA">
                <Input placeholder="Ví dụ: /ˈkɑːntrækt/" />
              </Form.Item>
            </Col>
            <Col span={12}>
              <Form.Item name="part_of_speech" label="Từ loại">
                <Input placeholder="Ví dụ: noun, verb, adjective..." />
              </Form.Item>
            </Col>
          </Row>
          <Form.Item
            name="meaning_vi"
            label="Nghĩa tiếng Việt"
            rules={[{ required: true, message: "Vui lòng nhập nghĩa tiếng Việt" }]}
          >
            <Input.TextArea rows={2} placeholder="Ví dụ: hợp đồng" />
          </Form.Item>
          <Form.Item name="example_sentence" label="Câu ví dụ tiếng Anh">
            <Input.TextArea
              rows={2}
              placeholder="Ví dụ: Both parties signed the contract yesterday."
            />
          </Form.Item>
          <Form.Item name="example_translation" label="Dịch câu ví dụ">
            <Input.TextArea
              rows={2}
              placeholder="Ví dụ: Cả hai bên đã ký hợp đồng vào hôm qua."
            />
          </Form.Item>
        </Form>
      </Modal>

      <Modal
        title="Quản lý chủ đề từ vựng TOEIC"
        open={topicModalOpen}
        onCancel={() => {
          setTopicModalOpen(false);
          setEditingTopic(null);
          topicForm.resetFields();
        }}
        footer={null}
        width={620}
      >
        <Form
          form={topicForm}
          layout="inline"
          style={{ marginBottom: 16, gap: 8 }}
        >
          <Form.Item
            name="name"
            rules={[{ required: true, message: "Nhập tên chủ đề" }]}
            style={{ flex: 1 }}
          >
            <Input placeholder="Tên chủ đề (ví dụ: Finance)" />
          </Form.Item>
          <Form.Item name="description" style={{ flex: 1 }}>
            <Input placeholder="Mô tả ngắn (tùy chọn)" />
          </Form.Item>
          <Button
            type="primary"
            loading={savingTopic}
            onClick={handleSaveTopic}
          >
            {editingTopic ? "Cập nhật" : "Thêm"}
          </Button>
          {editingTopic && (
            <Button
              onClick={() => {
                setEditingTopic(null);
                topicForm.resetFields();
              }}
            >
              Hủy
            </Button>
          )}
        </Form>

        <Table
          rowKey="topic_id"
          size="small"
          pagination={false}
          dataSource={topics}
          columns={[
            {
              title: "Tên chủ đề",
              dataIndex: "topic_name",
              render: (text) => <strong>{text}</strong>,
            },
            {
              title: "Mô tả",
              dataIndex: "description",
              render: (text) => text || "—",
            },
            {
              title: "Số từ",
              dataIndex: "word_count",
              width: 80,
              align: "center",
            },
            {
              title: "Thao tác",
              width: 96,
              align: "right",
              render: (_, record) => (
                <Space size={4}>
                  <Tooltip title="Sửa chủ đề">
                    <Button
                      size="small"
                      type="text"
                      icon={<EditOutlined />}
                      aria-label="Sửa chủ đề"
                      onClick={() => {
                        setEditingTopic(record);
                        topicForm.setFieldsValue({
                          name: record.topic_name,
                          description: record.description,
                        });
                      }}
                    />
                  </Tooltip>
                  <Popconfirm
                    title={`Xóa chủ đề "${record.topic_name}"?`}
                    onConfirm={() => handleDeleteTopic(record.topic_id)}
                    okText="Xóa"
                    cancelText="Hủy"
                  >
                    <Tooltip title="Xóa chủ đề">
                      <Button
                        size="small"
                        type="text"
                        danger
                        icon={<DeleteOutlined />}
                        aria-label="Xóa chủ đề"
                      />
                    </Tooltip>
                  </Popconfirm>
                </Space>
              ),
            },
          ]}
        />
      </Modal>

      <Modal
        title="Import từ vựng từ file Excel (.xlsx, .xls, .csv)"
        open={importModalOpen}
        onCancel={() => {
          if (!importing) setImportModalOpen(false);
        }}
        onOk={handleConfirmImport}
        confirmLoading={importing}
        okText={
          importRows.length
            ? `Nhập ${importRows.length} từ vựng`
            : "Nhập dữ liệu"
        }
        okButtonProps={{ disabled: !importRows.length }}
        cancelText="Hủy"
        width={760}
      >
        <div style={{ display: "flex", flexDirection: "column", gap: 14 }}>
          <div
            style={{
              display: "flex",
              justifyContent: "space-between",
              alignItems: "center",
              flexWrap: "wrap",
              gap: 10,
            }}
          >
            <span className="muted">
              Các cột hỗ trợ: <strong>word</strong> (bắt buộc),{" "}
              <strong>meaning_vi</strong> (bắt buộc),{" "}
              <strong>part_of_speech</strong>, <strong>pronunciation</strong>,{" "}
              <strong>topic_name</strong>, <strong>example_sentence</strong>,{" "}
              <strong>example_translation</strong>.
            </span>
            <Button
              size="small"
              icon={<DownloadOutlined />}
              onClick={downloadExcelTemplate}
            >
              Tải file Excel mẫu
            </Button>
          </div>

          <Row gutter={12} align="middle">
            <Col xs={24} sm={12}>
              <div style={{ fontSize: 13, fontWeight: 500, marginBottom: 4 }}>
                Chủ đề mặc định (nếu file không ghi cột topic_name):
              </div>
              <Select
                allowClear
                style={{ width: "100%" }}
                placeholder="Tự động theo cột topic_name trong file"
                value={importDefaultTopicId}
                onChange={setImportDefaultTopicId}
                options={topics.map((t) => ({
                  value: t.topic_id,
                  label: t.topic_name,
                }))}
              />
            </Col>
            <Col xs={24} sm={12}>
              <Upload.Dragger
                accept=".xlsx,.xls,.csv"
                showUploadList={false}
                beforeUpload={handleParseExcel}
                style={{ padding: "8px 12px" }}
              >
                <p
                  className="ant-upload-drag-icon"
                  style={{ marginBottom: 4 }}
                >
                  <InboxOutlined style={{ fontSize: 24, color: "#0f766e" }} />
                </p>
                <p style={{ margin: 0, fontSize: 13, fontWeight: 500 }}>
                  {importFileName
                    ? `Đã chọn: ${importFileName}`
                    : "Kéo thả hoặc bấm để chọn file Excel / CSV"}
                </p>
              </Upload.Dragger>
            </Col>
          </Row>

          {importErrors.length > 0 && (
            <Alert
              type="warning"
              showIcon
              message={`Có ${importErrors.length} dòng bị bỏ qua do thiếu thông tin bắt buộc`}
              description={
                <div style={{ maxHeight: 80, overflowY: "auto", fontSize: 12 }}>
                  {importErrors.slice(0, 10).map((e, i) => (
                    <div key={i}>{e}</div>
                  ))}
                </div>
              }
            />
          )}

          {importRows.length > 0 && (
            <div>
              <div
                style={{
                  fontSize: 13,
                  fontWeight: 600,
                  marginBottom: 8,
                  color: "#0f766e",
                }}
              >
                Xem trước {importRows.length} từ vựng hợp lệ sẵn sàng import:
              </div>
              <Table
                size="small"
                rowKey="key"
                dataSource={importRows}
                pagination={{ pageSize: 5, showSizeChanger: false }}
                columns={[
                  {
                    title: "Từ vựng",
                    dataIndex: "word",
                    width: 140,
                    render: (text, r) => (
                      <div>
                        <strong>{text}</strong>
                        {r.pronunciation && (
                          <div style={{ fontSize: 11, color: "#6b7280" }}>
                            {r.pronunciation}
                          </div>
                        )}
                      </div>
                    ),
                  },
                  {
                    title: "Từ loại",
                    dataIndex: "part_of_speech",
                    width: 90,
                    render: (v) => (v ? <Tag>{v}</Tag> : "—"),
                  },
                  {
                    title: "Chủ đề",
                    dataIndex: "topic_name",
                    width: 120,
                    render: (v) =>
                      v ? (
                        <Tag color="cyan">{v}</Tag>
                      ) : importDefaultTopicId ? (
                        <Tag color="cyan">
                          {topics.find(
                            (t) => t.topic_id === importDefaultTopicId,
                          )?.topic_name || "Mặc định"}
                        </Tag>
                      ) : (
                        <Tag>Chưa phân loại</Tag>
                      ),
                  },
                  {
                    title: "Nghĩa tiếng Việt",
                    dataIndex: "meaning_vi",
                    width: 180,
                  },
                  {
                    title: "Câu ví dụ",
                    dataIndex: "example_sentence",
                    render: (v) => v || "—",
                  },
                ]}
              />
            </div>
          )}
        </div>
      </Modal>
    </div>
  );
}
