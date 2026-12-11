### S23: remote-update-lock-multi-server

**Result: PASS** (23 checkpoints, 0 failed)

#### Sequence

- SEQ01 Expose s23-dut-1796976923 on B and on C, s23-bonly-1796976923 on B, and a local s23-dut-1796976923 on A
- SEQ02 From A, hold s23-dut-1796976923 on B and on C, and update each one through its serverId
- SEQ03 Each update landed on its own server, and only there
- SEQ04 Both leases were released; B's resource stays disabled

#### Checkpoints

| ID | Step | API / Action | Expected | Actual | Result |
|---|---|---|---|---|---|
| CP01 | Build result | Build API | SUCCESS | SUCCESS | PASS |
| CP02 | The body ran to its end | grep console.txt | contains 'S23_BODY_END' | found | PASS |
| CP03 | B's resource was disabled through serverId 'b' | grep console.txt | contains 'Resource [s23-dut-1796976923] disabled on server [b]' | found | PASS |
| CP04 | C's resource was updated through env.CV_SERVER_ID | grep console.txt | contains 'Resource [s23-dut-1796976923] updated on server [c].' | found | PASS |
| CP05 | A resource held on B, named with serverId 'c', is refused | grep console.txt | contains 'REFUSED b-only via c: This build does not hold [s23-bonly-1796976923] on the remote server c' | found | PASS |
| CP06 | ...and not sent anywhere else instead | grep console.txt | does not contain 'ACCEPTED b-only via c' | absent | PASS |
| CP07 | B: note from the 'b' update | Groovy on b | s23 via b | s23 via b | PASS |
| CP08 | B: label from the 'b' update | Groovy on b | true | true | PASS |
| CP09 | B: no label from the 'c' update | Groovy on b | false | false | PASS |
| CP10 | B: disabled, with the client named | Groovy on b | [remote: jenkins-a] s23 broken on b | [remote: jenkins-a] s23 broken on b | PASS |
| CP11 | C: note from the 'c' update | Groovy on c | s23 via c | s23 via c | PASS |
| CP12 | C: label from the 'c' update | Groovy on c | true | true | PASS |
| CP13 | C: no label from the 'b' update | Groovy on c | false | false | PASS |
| CP14 | C: not disabled by the 'b' update | Groovy on c | false | false | PASS |
| CP15 | B's extra: note from its own update, not the refused one | Groovy on b | s23 extra via b | s23 extra via b | PASS |
| CP16 | A: the local resource of that name exists | Groovy on a | true | true | PASS |
| CP17 | A: its note is untouched | Groovy on a |  |  | PASS |
| CP18 | A: no label from either update | Groovy on a | false | false | PASS |
| CP19 | A: not disabled | Groovy on a | false | false | PASS |
| CP20 | B's resource released | Groovy resource state on b | free: not locked, no lease, not reserved | free | PASS |
| CP21 | B's extra released | Groovy resource state on b | free: not locked, no lease, not reserved | free | PASS |
| CP22 | C's resource released | Groovy resource state on c | free: not locked, no lease, not reserved | free | PASS |
| CP23 | B's resource still disabled after the release | Groovy on b | true | true | PASS |

#### Summary

- build_url: http://127.0.0.1:8081/jenkins/job/s23-update-two-servers/1/
- result: SUCCESS

#### Artifacts

- console: /home/ksato/projects/jenkins/rlr/lockable-resources-remote-notes/dev/jenkins-env/../reports/20261211165809-e2e-test/remote-update-lock-multi-server/console.txt
- resource attributes: /home/ksato/projects/jenkins/rlr/lockable-resources-remote-notes/dev/jenkins-env/../reports/20261211165809-e2e-test/remote-update-lock-multi-server/resource-attrs.txt

