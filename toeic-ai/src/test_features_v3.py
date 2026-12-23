import unittest
import pandas as pd
from build_features_v3 import build_features, fold_of, FEATURES


class FeaturesV3Tests(unittest.TestCase):
    def setUp(self):
        self.other = next(u for u in range(2, 100) if fold_of(u) != fold_of(1))
        self.meta = pd.DataFrame([
            dict(question_id=10, bundle_id=1, part=3, tags='1 1 2'),
            dict(question_id=11, bundle_id=1, part=3, tags=None),
            dict(question_id=12, bundle_id=2, part=3, tags='99')])
        self.rows = pd.DataFrame([
            dict(row_id=1,user_id=1,timestamp=0,group_id=1,content_id=10,part=3,split='train',answered_correctly=1),
            dict(row_id=2,user_id=1,timestamp=0,group_id=1,content_id=11,part=3,split='train',answered_correctly=0),
            dict(row_id=3,user_id=1,timestamp=1,group_id=2,content_id=10,part=3,split='validation',answered_correctly=1),
            dict(row_id=4,user_id=1,timestamp=2,group_id=3,content_id=12,part=3,split='test',answered_correctly=0),
            dict(row_id=5,user_id=self.other,timestamp=0,group_id=4,content_id=10,part=3,split='train',answered_correctly=0)])

    def build(self, rows=None):
        return build_features(self.rows if rows is None else rows, self.meta)[0].set_index('row_id')

    def test_current_group_labels_do_not_change_its_features(self):
        original = self.build()
        changed = self.rows.copy()
        changed.loc[changed.group_id.eq(1), 'answered_correctly'] = [0, 1]
        pd.testing.assert_frame_equal(original.loc[[1, 2], FEATURES], self.build(changed).loc[[1, 2], FEATURES])

    def test_group_history_updates_after_entire_group_and_repeat(self):
        data = self.build()
        self.assertEqual(data.loc[1, 'attempt_count'], 0)
        self.assertEqual(data.loc[2, 'attempt_count'], 0)
        self.assertEqual(data.loc[3, 'attempt_count'], 2)
        self.assertEqual(data.loc[3, 'user_question_count'], 1)
        self.assertEqual(data.loc[1, 'tag_count'], 2)
        self.assertEqual(data.loc[3, 'user_tag_evidence_mean'], 1)

    def test_future_labels_do_not_change_prior_features_or_catalog(self):
        changed = self.rows.copy()
        changed.loc[changed.split.ne('train'), 'answered_correctly'] = 0
        original = self.build()
        pd.testing.assert_frame_equal(original.loc[[1, 2, 3, 5], FEATURES], self.build(changed).loc[[1, 2, 3, 5], FEATURES])
        _, before = build_features(self.rows, self.meta)
        _, after = build_features(changed, self.meta)
        self.assertEqual(before, after)

    def test_unseen_items_and_missing_tags_have_fallback(self):
        data = self.build()
        self.assertEqual(data.loc[4, 'question_unseen'], 1)
        self.assertEqual(data.loc[4, 'question_count'], 0)
        self.assertEqual(data.loc[2, 'tags_missing'], 1)
        self.assertEqual(data.loc[2, 'user_tag_acc'], .5)

    def test_oof_catalog_excludes_entire_user_fold(self):
        data = self.build()
        self.assertEqual(data.loc[1, 'question_count'], 1)
        self.assertEqual(data.loc[3, 'question_count'], 2)
        # Training prior excludes the current learner's labels too.
        self.assertAlmostEqual(data.loc[1, 'question_acc'], (20/3)/21)

    def test_invalid_groups_or_order_rejected(self):
        bad = self.rows.copy(); bad.loc[bad.row_id.eq(2), 'split'] = 'test'
        with self.assertRaises(ValueError): self.build(bad)

    def test_frozen_catalog_ignores_evaluation_labels(self):
        _, catalog = build_features(self.rows, self.meta)
        evaluation = self.rows.copy()
        evaluation['split'] = 'test'
        original, returned = build_features(evaluation, self.meta, frozen_catalog=catalog)
        changed = evaluation.copy()
        changed.loc[changed.group_id.eq(1), 'answered_correctly'] = [0, 1]
        other, _ = build_features(changed, self.meta, frozen_catalog=catalog)
        cols = ['question_acc', 'question_count', 'tag_acc', 'tag_evidence_mean']
        pd.testing.assert_frame_equal(original[cols], other[cols])
        pd.testing.assert_frame_equal(original.loc[original.group_id.eq(1), FEATURES], other.loc[other.group_id.eq(1), FEATURES])
        self.assertEqual(returned, catalog)
        with self.assertRaises(ValueError):
            build_features(self.rows, self.meta, frozen_catalog=catalog)
        bad = self.rows.copy(); bad.loc[bad.row_id.eq(4), 'split'] = 'train'
        with self.assertRaises(ValueError): self.build(bad)
        bad = self.rows.copy(); bad.loc[bad.row_id.eq(4), 'group_id'] = 1
        with self.assertRaises(ValueError): self.build(bad)


if __name__ == '__main__':
    unittest.main()
