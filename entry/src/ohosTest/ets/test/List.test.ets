import meetscribeTest, { meetscribeIntegrationTest } from './Meetscribe.test';

export default function testsuite() {
  meetscribeTest();
  meetscribeIntegrationTest();
}
