"""Small in-memory evidence only; no artifact fitting, database or report writes."""
import unittest
import pandas as pd
from audit_riiid_v2_parts import replay, freeze_profiles, rank_audit, interval, pair_loss


class RiiidPartAuditTests(unittest.TestCase):
    config={'elapsed_median_ms':21000}

    def data(self):
        return pd.DataFrame([
            dict(row_id=i,user_id=1,timestamp=i//2,group_id=i//2,content_id=item,part=part,
                 answered_correctly=y,prior_question_elapsed_time=None)
            for i,(item,part,y) in enumerate([(1,1,1),(2,1,0),(3,2,1),(4,2,1),(1,1,0),(5,1,1),(6,2,0),(6,2,1)])])

    def test_replay_commits_whole_group_and_never_uses_own_label(self):
        data=self.data()
        before=replay(data,self.config).set_index('row_id')
        data.loc[data.group_id.eq(0),'answered_correctly']=[0,0]
        after=replay(data,self.config).set_index('row_id')
        cols=['attempt_count','user_acc','user_part_count','user_part_acc']
        pd.testing.assert_frame_equal(before.loc[[0,1],cols],after.loc[[0,1],cols])
        self.assertEqual(before.loc[2,'attempt_count'],2)
        self.assertEqual(before.loc[0,'user_acc'],.5)
        self.assertEqual(before.loc[0,'prior_elapsed_seconds'],21)

    def test_profile_freezes_once_for_all_parts_and_removes_seen_and_repeated_targets(self):
        d=self.data();f=freeze_profiles(d,d.group_id.ge(2),self.config,{p:.5 for p in range(1,8)})
        self.assertEqual(len(f),7)
        self.assertEqual(f.at[0,'attempt_count'],4)
        self.assertEqual(f.at[0,'target_item_ids'],[5])
        self.assertEqual(f.at[1,'target_item_ids'],[6])
        self.assertEqual(f.at[1,'target_labels'],[0])
        self.assertEqual(f.at[2,'available_target'],0)

    def test_target_changes_do_not_change_frozen_features(self):
        d=self.data();tail=d.group_id.ge(2)
        a=freeze_profiles(d,tail,self.config,{p:.5 for p in range(1,8)})
        d.loc[tail,'answered_correctly']=1-d.loc[tail,'answered_correctly']
        b=freeze_profiles(d,tail,self.config,{p:.5 for p in range(1,8)})
        pd.testing.assert_frame_equal(a[['user_acc','user_part_acc','attempt_count','user_part_count']],b[['user_acc','user_part_acc','attempt_count','user_part_count']])

    def test_pair_ties_and_bootstrap(self):
        self.assertEqual(pair_loss(0,1),.5)
        self.assertEqual(pair_loss(-1,-1),0)
        self.assertEqual(pair_loss(-1,1),1)
        self.assertIsNone(interval([1]))
        self.assertEqual(interval([1,2,3]),interval([1,2,3]))

    def test_ranking_model_can_beat_history_and_tied_priority_is_not_cherry_picked(self):
        f=pd.DataFrame([dict(user_id=1,part=p,distinct_history=10,history_first_correct=5,available_target=10,
            target_labels=labels,v2=v,laplace=.5,raw_accuracy=.5,part_train_prior=.5)
            for p,labels,v in [(1,[0]*10,.2),(2,[1]*10,.8)]])
        r,_=rank_audit(f,10);c=r['cohorts']['at_least_two_parts']
        self.assertEqual(c['methods']['v2']['macro_pairwise_loss'],0)
        self.assertEqual(c['methods']['laplace']['macro_pairwise_loss'],.5)
        self.assertEqual(c['methods']['laplace']['macro_priority_regret'],.5)
        self.assertEqual(r['cohorts']['all_seven_parts']['learners'],0)

    def test_only_registered_number_of_target_answers_used(self):
        f=pd.DataFrame([dict(user_id=1,part=p,distinct_history=10,history_first_correct=5,available_target=20,
            target_labels=[y]*10+[1-y]*10,v2=.5,laplace=.5,raw_accuracy=.5,part_train_prior=.5)
            for p,y in [(1,0),(2,1)]])
        r,_=rank_audit(f,10)
        self.assertEqual(r['cohorts']['at_least_two_parts']['compared_pairs'],1)
        r,_=rank_audit(f,20)
        self.assertEqual(r['cohorts']['at_least_two_parts']['learners'],0) # insufficient history

    def test_one_part_never_becomes_seven_part_ranking(self):
        f=pd.DataFrame([dict(user_id=1,part=5,distinct_history=10,history_first_correct=5,available_target=10,
            target_labels=[1]*10,v2=.5,laplace=.5,raw_accuracy=.5,part_train_prior=.5)])
        r,_=rank_audit(f,10)
        self.assertEqual(r['eligible_users_any'],1)
        self.assertEqual(r['cohorts']['at_least_two_parts']['learners'],0)
        self.assertIsNone(r['cohorts']['all_seven_parts']['methods']['v2']['macro_mae'])

    def test_duplicate_source_rows_rejected(self):
        d=self.data();d.loc[1,'row_id']=0
        with self.assertRaises(ValueError):replay(d,self.config)


if __name__=='__main__':
    unittest.main()
