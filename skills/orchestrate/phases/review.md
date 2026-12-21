---
description: Expert review of the plan. One plan critic always, plus risk lenses selected by what the plan touches.
---

# Expert Plan Review

구현 전에 플랜의 결함을 잡는다. 비평가 1명은 항상 실행하고, 플랜이 실제로 건드리는 리스크 영역의 렌즈만 추가한다.

## 0. State Guard

[State Guard](../SKILL.md#state-guard)를 수행한다 (`currentPhase = "review"`).

`speed`가 `fast`면 이 phase는 생략 대상이므로, 여기 도달했다면 사용자가 단독 실행한 것이다. AskUserQuestion으로 실행 여부를 확인한다. 실행하면 아래를 그대로 수행하고 끝에 `gates.review = true`로 기록한다. 취소하면 STOP하고 `/orchestrate --only impl`을 안내한다.

## 1. Select Reviewers

`planFile`을 Read한다. 리뷰어는 프로젝트 유형이 아니라 플랜이 실제로 건드리는 것으로 고른다. 할 일이 없는 리뷰어도 무언가를 찾아내므로, 관련 없는 렌즈는 토큰과 노이즈만 늘린다.

### 비평가 (항상)

`architect` 1명 (모델: [Models](../SKILL.md#models)). 플랜 전체를 보고 아래를 판단한다.

1. **스펙 충족**: Requirements의 목표와 수락 예시가 전부 Implementation Phases의 작업 항목에 대응하는가. 요청되지 않은 항목이 끼어들지 않았는가.
2. **실현 가능성**: `patternAnchors`와 실제 코드 기준으로, 플랜이 가정한 구조·API가 존재하는가.
3. **접점**: 병렬 워커가 공유하는데 선행 phase에서 고정되지 않은 타입·인터페이스가 있는가. 워커 간 담당 파일이 겹치는가. 레이어·모듈 경계가 맞는가 (`projectType`에 따라 백엔드는 레이어·의존성 방향, 프론트엔드는 컴포넌트·상태 경계).
4. **검증 가능성**: 워커별 검증 명령이 실제로 실행되고 그 워커의 작업을 확인하는가. 수락 예시 중 어떤 테스트로도 옮겨지지 않는 것이 있는가.
5. **신설**: New Surface의 항목마다 같은 일을 하는 방법이 프레임워크·기존 코드·컨벤션 파일에 이미 있지 않은가. 작업 항목이 New Surface에 없는 공용 요소를 암묵적으로 요구하지 않는가. 플랜이 정한 파일명·식별자가 같은 계층의 기존 이름 형식과 맞는가.

### 리스크 렌즈 (해당할 때만)

| 트리거 | Agent (subagent_type) | Review Focus |
|--------|----------------------|--------------|
| 테이블·컬럼·인덱스 추가/변경, 마이그레이션 | `schema-designer` | 테이블 구조, 관계, 인덱스, 마이그레이션 안전성(비가역·락), 제약조건, 네이밍 |
| auth/authz, public 엔드포인트, 시크릿·토큰, 사용자 입력을 쿼리·명령·HTML로 넘김 | `security-reviewer` | 인증·인가 우회, injection, XSS·CSP, 민감 데이터 노출, rate limiting, 입력 검증 |
| 엔드포인트 신설·변경, 요청/응답 계약 변경 | `api-designer` | REST 규칙, 에러 응답 형식, 페이지네이션, 버전관리, DTO 경계, breaking change |
| 목록·대량 조회, 배치·루프 안 I/O, 새 쿼리 경로, 번들에 의존성 추가 | `performance-reviewer` | N+1, 누락 인덱스, 트랜잭션 범위 / 번들 사이즈, 렌더링, 요청 워터폴 |
| 화면·컴포넌트 신설·변경 | `ux-reviewer` | 접근성(a11y), 반응형, 로딩/에러/빈 상태, 인터랙션 패턴 |

- 트리거가 애매하면 추가한다. 다만 "혹시 몰라서" 전부 켜지는 않는다.
- 해당 렌즈가 없으면 비평가 1명만 실행한다.
- 선택 결과(켠 렌즈와 그 트리거)를 플랜 markdown의 Status 아래에 한 줄로 남긴다.

## 2. Launch Reviews

모든 리뷰어를 한 메시지에서 동시에 Task로 띄우고 턴을 끝낸다 ([Waiting for Agents](../SKILL.md#waiting-for-agents)). 단순 fan-out이라 Workflow 스크립트는 쓰지 않는다.

프롬프트:

```
{workPath}의 구현 플랜을 리뷰하세요. 구현 전 단계이므로, 지금 고치지 않으면 구현 후 재작업이 될 결함을 찾는 것이 목적입니다.

- 플랜 파일: {planFile}
- 기술 스택: {techStack}
- 컨벤션 파일: {conventionsFile} (이 프로젝트에서 정해진 방법입니다)

## 리뷰 관점
{이 리뷰어의 관점: 비평가는 위 1~5, 렌즈는 표의 Review Focus}

## 참조 패턴
이 프로젝트에서 같은 일을 이미 하고 있는 코드입니다. 플랜이 기존 관례와 맞는지 판단하는 기준으로 쓰세요.
{patternAnchors를 "- {path}: {role}" 형태로 나열}
참조 패턴으로 답이 나오지 않는 부분만 관련 파일을 좁게 찾아보세요. 광역 탐색은 리뷰 시간의 대부분을 차지합니다.

## 제약
- 파일을 만들거나 고치지 않습니다.
- CRITICAL/HIGH에는 evidence가 필요합니다: 플랜의 어느 문장이 실제 코드(file:line)의 어떤 사실과 충돌하는지. 근거를 댈 수 없으면 MEDIUM 이하로 매기세요.

## 출력 형식
아래 JSON 하나만 출력하세요.
{
  "agent": "{subagent_type}",
  "findings": [
    { "severity": "CRITICAL | HIGH | MEDIUM | LOW", "finding": "...", "recommendation": "...", "evidence": "플랜 §X의 '...' ↔ src/a.ts:42: ..." }
  ]
}
문제가 없으면 "findings": []
```

`conventionsFile`이 null이면 "컨벤션 파일" 줄을 뺀다. `patternAnchors`가 비어 있으면 "참조 패턴" 절을 빼고 `플랜과 직접 관련된 범위로 좁혀 기존 코드의 관례를 확인하세요.`를 넣는다.

## 3. Verify & Fix

1. CRITICAL/HIGH를 [Findings Verification](../SKILL.md#findings-verification)으로 확인한다. 코드 없이 플랜만 본 리뷰는 false positive가 많다.
2. **추상화·확장성 추가 요구는 MEDIUM으로 내린다.** 구현체가 하나뿐인 인터페이스·팩토리, 지금 설정하는 곳이 없는 config, "나중에 확장하려면" 목적의 레이어를 추가하라는 권고가 해당한다. 이 루프는 플랜의 결함을 고치는 자리이고 플랜을 키우는 자리가 아니다. 보안·권한·데이터 정합성·입력 검증·접근성 지적은 이 규칙의 대상이 아니며 원래 severity를 유지한다.
3. 남은 결과로 처리한다 (`attempts.planFix`, 최대 2회).

| 조건 | 처리 |
|------|------|
| 확인된 CRITICAL/HIGH가 있다 | `attempts.planFix` +1, [Retry Log](../SKILL.md#retry-log) 기록 → 플랜 수정 → 그 지적을 낸 리뷰어만 다시 실행 |
| MEDIUM 이하만 남았다 | `auto`: 진행 (완료 보고에 합산) / `gated`: 보고 후 진행 여부 확인 |
| `attempts.planFix = 2`인데 CRITICAL/HIGH가 남았다 | STOP하고 사용자 판단을 받는다 ([Escalation](../SKILL.md#escalation) 6번) |

## 4. Gate 2: Expert Approval

CRITICAL/HIGH가 모두 해소되면 플랜 markdown의 Status를 갱신한다.

```
Status: Plan approved
Approved: {날짜}
Reviews: {agent} OK | {agent} OK
```

- `auto`: 발화 없이 통과한다.
- `gated`: 리뷰 결과 요약을 출력하고 승인받는다.

통과하면 기록한다: `expertReviews`(리뷰어별 `"approved"`), `gates.review = true`, `currentPhase = "impl"`.

## 완료 조건

- 비평가와 선택한 렌즈가 리뷰를 마쳤고 선택 근거가 플랜에 남았다
- CRITICAL/HIGH를 evidence로 확인했고 확인된 것은 모두 해소됐다
- Gate 2 통과가 state에 기록됐다
