import unittest
import pandas as pd
from evaluate_new_users import prepare


class HoldoutProtocolTests(unittest.TestCase):
    def setUp(self):
        self.metadata = pd.DataFrame([{'question_id': 10, 'part': 3}, {'question_id': 11, 'part': 3}])
        self.raw = pd.DataFrame([
            {'row_id': 1, 'user_id': 1, 'timestamp': 0, 'content_id': 10, 'content_type_id': 0, 'task_container_id': 7, 'answered_correctly': 1},
            {'row_id': 2, 'user_id': 1, 'timestamp': 1, 'content_id': 99, 'content_type_id': 1, 'task_container_id': 7, 'answered_correctly': -1},
            {'row_id': 3, 'user_id': 1, 'timestamp': 2, 'content_id': 11, 'content_type_id': 0, 'task_container_id': 7, 'answered_correctly': 0},
            {'row_id': 4, 'user_id': 1, 'timestamp': 3, 'content_id': 10, 'content_type_id': 0, 'task_container_id': 8, 'answered_correctly': 1},
            {'row_id': 5, 'user_id': 2, 'timestamp': 0, 'content_id': 10, 'content_type_id': 0, 'task_container_id': 7, 'answered_correctly': 1},
        ])

    def test_lecture_boundaries_and_terminal_groups(self):
        data, excluded = prepare(self.raw, self.metadata)
        self.assertEqual(excluded, 1)
        self.assertEqual(data.group_id.nunique(), 3)
        self.assertEqual(data.loc[data.evaluate_tail, 'row_id'].tolist(), [4])
        self.assertEqual(data.loc[data.evaluate_first_group, 'row_id'].tolist(), [1])
        self.assertTrue(data.split.eq('test').all())

    def test_selection_does_not_depend_on_correctness(self):
        first, _ = prepare(self.raw, self.metadata)
        changed = self.raw.copy()
        changed.loc[changed.content_type_id.eq(0), 'answered_correctly'] = 0
        second, _ = prepare(changed, self.metadata)
        columns = ['row_id', 'group_id', 'evaluate_tail', 'evaluate_first_group']
        pd.testing.assert_frame_equal(first[columns], second[columns])

    def test_missing_question_metadata_is_not_silently_dropped(self):
        with self.assertRaises(ValueError):
            prepare(self.raw, self.metadata.loc[self.metadata.question_id.eq(10)])


if __name__ == '__main__':
    unittest.main()
