@IsTest
private class LLMRanker_Test {
    @IsTest
    static void readsAnArrayWrappedInProseAndAFence() {
        List<Object> arr = LLMRanker.parseArray('Here you go:\n```json\n[{"name":"a","score":0.9}]\n```');
        System.assertEquals(1, arr.size());
    }

    @IsTest
    static void anUnusableReplyGivesNothing() {
        System.assertEquals(0, LLMRanker.parseArray('I cannot rank these.').size());
        System.assertEquals(0, LLMRanker.parseArray('[not json]').size());
        System.assertEquals(0, LLMRanker.parseArray(null).size());
    }
}
