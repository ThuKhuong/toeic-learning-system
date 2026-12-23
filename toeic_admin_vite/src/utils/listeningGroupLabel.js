export function listeningGroupLabel(group, part) {
  if (part !== 4) return group.material_title || 'Hội thoại chưa có tiêu đề';
  const numbers = (group.questions || []).map(q => Number(q.source_question_number || q.order_in_test || q.number)).filter(n => Number.isSafeInteger(n) && n > 0).sort((a, b) => a - b);
  if (!numbers.length) return 'Nhóm câu hỏi Part 4';
  return numbers.length === 1 ? `Câu ${numbers[0]}` : `Câu ${numbers[0]}–${numbers.at(-1)}`;
}
