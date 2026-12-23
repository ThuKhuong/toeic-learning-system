import React, { useState, useEffect } from "react";
import {
  Card,
  Select,
  Tabs,
  Button,
  Space,
  message,
  Tag,
  Spin,
  Modal,
  Tooltip,
} from "antd";
import {
  PlayCircleOutlined,
  AudioOutlined,
  PauseOutlined,
} from "@ant-design/icons";
import { listeningService } from "../services";
import QuickListeningImport from '../components/QuickListeningImport';
import Part1QuestionList from '../components/Part1QuestionList';
import Part3GroupList from '../components/Part3GroupList';

import api from '../services/api';
import { listeningGroupLabel } from '../utils/listeningGroupLabel';

const Listening = () => {
  const [sourceSet, setSourceSet] = useState();
  const [sourceSets, setSourceSets] = useState([]);
  const [loading, setLoading] = useState({
    1: false,
    2: false,
    3: false,
    4: false,
  });

  const [questions, setQuestions] = useState({
    1: [],
    2: [],
    3: [],
    4: [],
  });

  const [currentPart, setCurrentPart] = useState(1);
  const [currentAudio, setCurrentAudio] = useState(null);
  const [playingAudioUrl, setPlayingAudioUrl] = useState(null);
  const [deleteModalVisible, setDeleteModalVisible] = useState(false);
  const [deleteTarget, setDeleteTarget] = useState(null);
  const [pagination, setPagination] = useState({
    1: { current: 1, pageSize: 10 },
    2: { current: 1, pageSize: 10 },
    3: { current: 1, pageSize: 10 },
    4: { current: 1, pageSize: 10 },
  });
  const API_URL = api.defaults.baseURL;
  const API_ROOT = API_URL.replace(/\/api$/, "");
  const resolveMediaUrl = (u) => {
    if (!u) return "";
    const s = String(u);
    if (
      s.startsWith("http://") ||
      s.startsWith("https://") ||
      s.startsWith("data:")
    )
      return s;
    if (s.startsWith("/uploads")) return `${API_ROOT}${s}`;
    return s;
  };
  const isPublicUrl = (u) => {
    if (!u) return false;
    const s = String(u);
    return (
      s.startsWith("http://") ||
      s.startsWith("https://") ||
      s.startsWith("data:") ||
      s.startsWith("/uploads")
    );
  };
  // Tai cau hoi cho tung part
  const loadQuestions = async (part) => {
    setLoading((prev) => ({ ...prev, [part]: true }));
    try {
      const response = await listeningService.getQuestionsGrouped(part, {
        limit: 100,
        source_set: sourceSet,
      });

      // Nhan response vao bien rows
      let rows = [];
      if (Array.isArray(response)) {
        rows = response;
      } else if (Array.isArray(response?.data)) {
        rows = response.data;
      } else if (Array.isArray(response?.items)) {
        rows = response.items;
      } else {
        console.warn(`Part ${part}: Unexpected response format`, response);
        rows = [];
      }
      setQuestions((prev) => {
        return { ...prev, [part]: rows };
      });
    } catch (error) {
      try {
        const fallback = await listeningService.getQuestionsByPart(part, {
          limit: 100,
        source_set: sourceSet,
        });
        const rows = Array.isArray(fallback)
          ? fallback
          : Array.isArray(fallback?.data)
            ? fallback.data
            : Array.isArray(fallback?.items)
              ? fallback.items
              : [];
        setQuestions((prev) => ({ ...prev, [part]: rows }));
      } catch (e2) {
        message.error(`Không thể tải câu hỏi Part ${part}`);
      }
    } finally {
      setLoading((prev) => ({ ...prev, [part]: false }));
    }
  };

  useEffect(() => {
    // Load all parts initially
    [1, 2, 3, 4].forEach((part) => loadQuestions(part));
  }, [sourceSet]);

  // Cleanup: dừng audio khi component unmount
  useEffect(() => {
    return () => {
      if (currentAudio) {
        currentAudio.pause();
        currentAudio.currentTime = 0;
      }
    };
  }, [currentAudio]);

  const handleTabChange = (activeKey) => {
    const part = parseInt(activeKey);
    stopAudio();
    setCurrentPart(part);
    // Luôn reload khi chuyển tab để đảm bảo data mới nhất
    // Clear cache trước khi load để force reload
    setQuestions((prev) => ({ ...prev, [part]: [] }));
    loadQuestions(part);
  };

  const playAudio = (audioUrl) => {
    if (!audioUrl) {
      message.warning("Không có file audio");
      return;
    }

    // Nếu đang phát cùng một audio, dừng lại
    if (playingAudioUrl === audioUrl && currentAudio) {
      stopAudio();
      return;
    }

    // Dừng audio cũ nếu có
    if (currentAudio) {
      currentAudio.pause();
      currentAudio.currentTime = 0;
    }

    // Tạo và phát audio mới
    const audio = new Audio(audioUrl);
    audio.play().catch((error) => {
      message.error("Không thể phát audio");
      console.error("Audio play error:", error);
      setCurrentAudio(null);
      setPlayingAudioUrl(null);
    });

    // Lưu audio object và URL
    setCurrentAudio(audio);
    setPlayingAudioUrl(audioUrl);

    // Khi audio kết thúc, reset state
    audio.addEventListener("ended", () => {
      setCurrentAudio(null);
      setPlayingAudioUrl(null);
    });

    // Khi có lỗi, reset state
    audio.addEventListener("error", () => {
      setCurrentAudio(null);
      setPlayingAudioUrl(null);
    });
  };

  const stopAudio = () => {
    if (currentAudio) {
      currentAudio.pause();
      currentAudio.currentTime = 0;
      setCurrentAudio(null);
      setPlayingAudioUrl(null);
    }
  };

  const deleteQuestion = async (id, part) => {
    try {
      await listeningService.deleteQuestion(id);
      await loadQuestions(part);
      message.success("Đã xóa câu hỏi");
    } catch (e) {
      const errorMsg =
        e?.response?.data?.error || e?.message || "Xóa câu hỏi thất bại";
      message.error(errorMsg);
      console.error(e);
    }
  };

  const deleteMaterial = async (materialId, part) => {
    if (!materialId) {
      message.error("Không tìm thấy material_id");
      throw new Error("Material ID is required");
    }

    try {
      await listeningService.deleteMaterial(materialId);

      // Clear cache bằng cách set state rỗng trước
      setQuestions((prev) => {
        return { ...prev, [part]: [] };
      });

      // Đợi một chút để đảm bảo state đã update
      await new Promise((resolve) => setTimeout(resolve, 200));

      // Reset pagination về trang 1
      setPagination((prev) => ({
        ...prev,
        [part]: { current: 1, pageSize: prev[part]?.pageSize || 10 },
      }));

      // Reload questions
      await loadQuestions(part);

      // Đợi thêm một chút để đảm bảo data đã load xong
      await new Promise((resolve) => setTimeout(resolve, 300));

      message.success("Đã xóa material và tất cả câu hỏi liên quan");
    } catch (e) {
      // Xử lý lỗi từ API interceptor (đã được transform thành Error object)
      let errorMsg = "Xóa material thất bại";

      if (e.message) {
        errorMsg = e.message;
      } else if (e.response?.data?.error) {
        errorMsg = e.response.data.error;
      } else if (typeof e === "string") {
        errorMsg = e;
      }

      // Hiển thị message phù hợp
      if (
        errorMsg.includes("đang được sử dụng trong") ||
        errorMsg.includes("đã nằm trong bài thi")
      ) {
        Modal.error({
          title: "Không thể xóa material",
          content: errorMsg,
          okText: "Đã hiểu",
        });
      } else if (
        errorMsg.includes("not found") ||
        errorMsg.includes("không tồn tại")
      ) {
        message.error("Material không tồn tại");
      } else {
        message.error("Xóa material thất bại: " + errorMsg);
      }

      // Re-throw để caller có thể xử lý
      throw e;
    }
  };

  // Columns for Part 1 & 2 (individual questions)
  const getIndividualColumns = (part) => [
    ...(part === 1
      ? [
          {
            title: "Hình ảnh",
            key: "image",
            width: 180,
            className: "listening-part1__image-column",
            render: (_, record) =>
              isPublicUrl(record.image_url) ? (
                <img
                  src={resolveMediaUrl(record.image_url)}
                  alt="Photograph"
                  className="listening-part1__image"
                  style={{
                    display: "block",
                  }}
                />
              ) : (
                <Tag color="red">Thiếu ảnh</Tag>
              ),
          },
        ]
      : []),
    // Ẩn cột "Câu hỏi" cho Part 1 vì Part 1 không có câu hỏi text
    ...(part !== 1
      ? [
          {
            title: "Câu hỏi",
            dataIndex: "question_text",
            key: "question_text",
            render: (text) => text || "Không có nội dung",
          },
        ]
      : []),
    {
      title: "Audio",
      key: "audio",
      width: 220,
      align: "center",
      render: (_, record, index) => {
        // Chỉ hiển thị nút audio ở câu hỏi đầu tiên của nhóm (cùng audio_url)
        // Đối với Part 1, kiểm tra xem có câu hỏi nào trước đó có cùng audio_url không
        if (part === 1) {
          const currentAudioUrl = record.audio_url;
          const questionList = questions[part] || [];
          const isFirstInGroup = !questionList.some(
            (q, idx) => idx < index && q.audio_url === currentAudioUrl,
          );

          if (!isFirstInGroup) {
            // Không phải câu hỏi đầu tiên trong nhóm, hiển thị text thay vì nút
            return <Tag color="default">Cùng audio</Tag>;
          }
        }

        const audioUrl = resolveMediaUrl(record.audio_url);
        const isPlaying = playingAudioUrl === audioUrl;
        return (
          <Tooltip title={isPlaying ? "Dừng" : "Phát"}>
            <Button
              icon={isPlaying ? <PauseOutlined /> : <AudioOutlined />}
              size="small"
              onClick={() => playAudio(audioUrl)}
              disabled={!isPublicUrl(record.audio_url)}
              type={isPlaying ? "primary" : "default"}
            />
          </Tooltip>
        );
      },
    },
    {
      title: "Đáp án đúng",
      key: "correct_answer",
      width: 180,
      align: "center",
      render: (_, record) => <Tag color="green">{record.correct_answer}</Tag>,
    },
    {
      title: "Thao tác",
      key: "action",
      width: 150,
      align: "right",
      render: (_, record) => {
        const hasTestId = record.test_id;
        const disabledTooltip = hasTestId
          ? `Không thể xóa: Câu hỏi đã nằm trong bài thi "${
              record.test_name || "N/A"
            }"`
          : "";

        return (
          <Space>
            {/* Part 1 và Part 2 không có nút Sửa, chỉ có nút Xóa */}
            <Tooltip title={hasTestId ? disabledTooltip : "Xóa câu hỏi"}>
              <Button
                size="small"
                danger
                disabled={hasTestId}
                onClick={() =>
                  deleteQuestion(record.question_id, record.part_number || part)
                }
              >
                Xóa
              </Button>
            </Tooltip>
          </Space>
        );
      },
    },
  ];

  const renderPart1 = () => (
    <div className="listening-part1">
      <div className="listening-part1__toolbar">
        <QuickListeningImport part={1} onSuccess={() => loadQuestions(1)} />
      </div>
      <Part1QuestionList
        onRefresh={() => loadQuestions(1)}
        questions={questions[1]}
        loading={loading[1]}
        resolveMediaUrl={resolveMediaUrl}
        onDelete={deleteQuestion}
        onPlay={stopAudio}
      />
    </div>
  );

  const renderPart2 = () => (
    <div>
      <div className="listening-part1__toolbar">
        <QuickListeningImport part={2} onSuccess={() => loadQuestions(2)} />
      </div>
      <Part1QuestionList
        part={2}
        onRefresh={() => loadQuestions(2)}
        questions={questions[2]}
        loading={loading[2]}
        resolveMediaUrl={resolveMediaUrl}
        onDelete={deleteQuestion}
        onPlay={stopAudio}
      />
    </div>
  );

  const renderPart3 = () => (
    <Part3GroupList
      key={sourceSet || 'all-sources'}
      groups={questions[3] || []}
      loading={loading[3]}
      resolveMediaUrl={resolveMediaUrl}
      onPlay={stopAudio}
      onRefresh={() => loadQuestions(3)}
      onDelete={record => { setDeleteTarget(record); setDeleteModalVisible(true); }}
      importButton={<QuickListeningImport part={3} onSuccess={() => loadQuestions(3)} />}
    />
  );

  const renderPart4 = () => (
    <Part3GroupList
      key={`part4-${sourceSet || 'all-sources'}`}
      part={4}
      groups={questions[4] || []}
      loading={loading[4]}
      resolveMediaUrl={resolveMediaUrl}
      onPlay={stopAudio}
      onRefresh={() => loadQuestions(4)}
      onDelete={record => { setDeleteTarget({ ...record, part_number: 4 }); setDeleteModalVisible(true); }}
      importButton={<QuickListeningImport part={4} onSuccess={() => loadQuestions(4)} />}
    />
  );

  return (
    <div className={`question-bank-page${currentPart === 4 ? ' question-bank-page--part4' : ''}`}>
      <Card>
        <div className="data-toolbar">
          <span className="muted">Bộ đề nguồn</span>
          <Select allowClear showSearch placeholder="Tất cả bộ đề" style={{ width: 300, maxWidth: 'calc(100vw - 100px)' }} value={sourceSet} onChange={setSourceSet} onOpenChange={async visible => { if(visible) try { setSourceSets(await api.get('/admin/listening/source-sets')); } catch { message.error('Không thể tải bộ đề'); } }} options={sourceSets.map(value => ({ value, label: value }))} />
        </div>
        <Tabs
          defaultActiveKey="1"
          onChange={handleTabChange}
          items={[
            {
              key: "1",
              label: "Part 1 - Photographs",
              children: renderPart1(),
            },
            {
              key: "2",
              label: "Part 2 - Question & Response",
              children: renderPart2(),
            },
            {
              key: "3",
              label: "Part 3 - Conversations",
              children: currentPart === 3 ? renderPart3() : null,
            },
            {
              key: "4",
              label: "Part 4 - Talks",
              children: currentPart === 4 ? renderPart4() : null,
            },
          ]}
        />

        {/* Delete Confirmation Modal */}
        <Modal
          title="Xác nhận xóa"
          open={deleteModalVisible}
          onOk={async () => {
            if (!deleteTarget) return;
            try {
              const part = deleteTarget.part_number || deleteTarget.questions?.[0]?.part_number || 3;
              await deleteMaterial(deleteTarget.material_id, part);
              setDeleteModalVisible(false);
              setDeleteTarget(null);
            } catch (error) {
              // Error đã được xử lý trong deleteMaterial
              console.error("Delete failed:", error);
            }
          }}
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
              Bạn có chắc chắn muốn xóa material "
              {listeningGroupLabel(deleteTarget, deleteTarget.part_number || deleteTarget.questions?.[0]?.part_number || 3)}" và tất cả{" "}
              {deleteTarget.questions?.length || 0} câu hỏi liên quan?
            </p>
          )}
        </Modal>
      </Card>
    </div>
  );
};

export default Listening;


