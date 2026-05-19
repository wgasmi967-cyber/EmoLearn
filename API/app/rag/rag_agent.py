"""
app/rag/rag_agent.py
────────────────────────────────────────────────────────────
The RAG Agent — using HuggingFace router API (new format).

WHAT CHANGED:
- Updated to use router.huggingface.co (old api-inference.huggingface.co deprecated)
- Updated to OpenAI-compatible chat completions format
  (router now uses /v1/chat/completions instead of text-generation)
- Response parsing updated: data["choices"][0]["message"]["content"]
  instead of data[0]["generated_text"]
────────────────────────────────────────────────────────────
"""

import json
import re
import uuid
import asyncio
import httpx
from typing import List, Optional

from app.rag.retriever import DocumentRetriever
from app.schemas.quiz_schema import Quiz, Question, QuestionType, DifficultyLevel
from app.services.generation_memory import GenerationMemory, build_avoidance_constraints
from app.utils.config import settings
from app.utils.logger import logger


class RAGAgent:
    """
    Orchestrates the full RAG quiz generation pipeline.
    Uses HuggingFace router API (OpenAI-compatible format).
    """

    def __init__(self, retriever: DocumentRetriever, generation_memory: Optional[GenerationMemory] = None):
        """
        Initialize RAGAgent with an injected DocumentRetriever.
        
        Args:
            retriever: DocumentRetriever instance (typically created with shared VectorStoreManager)
            generation_memory: Optional session generation memory for diversity enforcement
        """
        self.retriever = retriever
        self.generation_memory = generation_memory

        # Auth header — sent with every request
        self.headers = {
            "Authorization": f"Bearer {settings.HUGGINGFACE_TOKEN}",
            "Content-Type": "application/json",
        }

        logger.info("RAGAgent initialized (HuggingFace router mode)")

    async def _call_hf_api(self, prompt: str) -> str:
        """
        Call HuggingFace router using the new OpenAI-compatible format.

        NEW URL FORMAT (replaces deprecated api-inference.huggingface.co):
          https://router.huggingface.co/hf-inference/models/{model}/v1/chat/completions

        NEW PAYLOAD FORMAT (replaces old text-generation format):
          OpenAI chat completions — messages: [{role, content}]

        NEW RESPONSE FORMAT:
          data["choices"][0]["message"]["content"]
          (replaces old data[0]["generated_text"])
        """
        # Use dedicated endpoint if provided, otherwise use router
        if settings.HF_INFERENCE_ENDPOINT:
            url = settings.HF_INFERENCE_ENDPOINT
        else:
            url = "https://router.huggingface.co/v1/chat/completions"

        # OpenAI-compatible chat completions payload
        payload = {
            "model": settings.LLM_MODEL_NAME,
            "messages": [
                {"role": "user", "content": prompt}
            ],
            "max_tokens": settings.LLM_MAX_NEW_TOKENS,
            "temperature": settings.LLM_TEMPERATURE,
        }

        logger.info(f"Calling HuggingFace router | url={url}")

        async with httpx.AsyncClient(timeout=120.0) as client:
            for attempt in range(1, 4):
                logger.info(f"API call attempt {attempt}/3")
                logger.info(f"HUGGINGFACE_TOKEN loaded: '{settings.HUGGINGFACE_TOKEN}'")

                response = await client.post(
                    url=url,
                    headers=self.headers,
                    json=payload,
                )

                if response.status_code == 200:
                    data = response.json()
                    # OpenAI-compatible response: choices[0].message.content
                    generated_text = data["choices"][0]["message"]["content"]
                    logger.info(f"API call successful | length={len(generated_text)} chars")
                    return generated_text

                elif response.status_code == 503:
                    logger.warning("Model loading on HF servers, waiting 20s...")
                    await asyncio.sleep(20)
                    continue

                elif response.status_code == 401:
                    raise RuntimeError(
                        "HuggingFace API: 401 Unauthorized. "
                        "Your HUGGINGFACE_TOKEN is missing or invalid. "
                        "Get your token at: https://huggingface.co/settings/tokens"
                    )

                elif response.status_code == 403:
                    raise RuntimeError(
                             f"403 Forbidden — full response: {response.text}"

                    )

                elif response.status_code == 429:
                    logger.warning("Rate limit hit. Waiting 60 seconds...")
                    await asyncio.sleep(60)
                    continue

                else:
                    raise RuntimeError(
                        f"HuggingFace API: {response.status_code} — {response.text[:300]}"
                    )

        raise RuntimeError("HuggingFace API failed after 3 attempts")

    async def generate_from_prompt(self, prompt: str) -> str:
        """Generate raw LLM output from a custom prompt."""
        return await self._call_hf_api(prompt)

    def _build_prompt(
        self,
        context_chunks: list,
        difficulty: str,
        num_questions: int,
        question_type: str | None = None,
        generation_memory: Optional[GenerationMemory] = None,
    ) -> str:
        """
        Build the engineered prompt using Mistral instruction format.

        FORMAT NOTE:
        Mistral-7B-Instruct uses [INST] ... [/INST] wrapping.
        If you switch models, update the format:
          - Llama-2:  <s>[INST] {prompt} [/INST]
          - Gemma:    <start_of_turn>user\n{prompt}<end_of_turn>
          - GPT-like: just use the prompt directly
        """
        context = "\n\n---\n\n".join(context_chunks)

        difficulty_instructions = {
            "easy":   "Focus on basic definitions, key terms, and simple facts from the text.",
            "medium": "Focus on understanding concepts, cause-effect relationships, and comparisons.",
            "hard":   "Focus on deep analysis, synthesis of multiple concepts, and critical thinking.",
        }
        diff_instruction = difficulty_instructions.get(difficulty, difficulty_instructions["medium"])

        question_type_instruction = ""
        if question_type in {"radio", "multiple_choice", "prompt", "fill_blank"}:
            question_type_instruction = (
                f'\nQUESTION TYPE CONSTRAINT:\n'
                f'- Generate ONLY "{question_type}" questions.\n'
                f'- Do not mix other question types.\n'
            )

        avoidance_constraints = build_avoidance_constraints(generation_memory)

        prompt = f"""[INST] You are an expert educational quiz generator.

Generate exactly {num_questions} quiz questions based ONLY on the DOCUMENT CONTEXT below.

RULES:
- Use ONLY the provided document context. Do NOT use external knowledge.
- Output ONLY valid JSON. No explanation, no preamble, no markdown backticks.

DIFFICULTY: {difficulty.upper()} — {diff_instruction}
{avoidance_constraints}
DOCUMENT CONTEXT:
{context}

QUESTION TYPES to mix:
- "radio": 4 options, exactly 1 correct answer or true/false format 
- "multiple_choice": 4 options, multiple correct (comma-separated in correct_answer)
- "prompt": open-ended, options must be null
- "fill_blank": sentence with ___ placeholder, options must be null
{question_type_instruction}

HINT GENERATION RULES:
- For "radio" or "multiple_choice": Generate a hint listing 2-3 wrong options to eliminate (format: "Not correct: option1, option2")
- For "prompt": Generate a hint as a guiding sentence (e.g., "Consider the relationship between ...")
- For "fill_blank": Set hint to null (answer is already easy to infer from context)

OUTPUT — ONLY this JSON structure, nothing else:
{{
  "questions": [
    {{
      "type": "radio",
      "question": "Question text?",
      "options": ["A", "B", "C", "D"],
      "correct_answer": "A ",
      "explanation": "Why A is correct based on the document.",
      "hint": "Not correct: B, D"
    }}
  ]
}}
in radio and multiple choice give the correct answer as the full option text (e.g "correct_answer": "Option A text") not just the letter. 
YOU MUST generate EXACTLY {num_questions} questions. No more, no less.
If you generate fewer than {num_questions} questions the output is INVALID.
Output ONLY the JSON. [/INST]"""

        return prompt

    def _extract_json(self, raw_text: str) -> dict:
        """
        Extract valid JSON from LLM raw output using 3 fallback strategies.

        Strategy 1: Parse entire text as JSON
        Strategy 2: Find { ... } block with regex
        Strategy 3: Find ```json ... ``` code block
        """
        # Strategy 1
        try:
            return json.loads(raw_text.strip())
        except json.JSONDecodeError:
            pass

        # Strategy 2
        for match in re.findall(r'\{[\s\S]*\}', raw_text):
            try:
                parsed = json.loads(match)
                if "questions" in parsed:
                    return parsed
            except json.JSONDecodeError:
                continue

        # Strategy 3
        for match in re.findall(r'```(?:json)?\s*([\s\S]*?)\s*```', raw_text):
            try:
                parsed = json.loads(match)
                if "questions" in parsed:
                    return parsed
            except json.JSONDecodeError:
                continue

        raise ValueError(f"No valid JSON found in LLM output: {raw_text[:400]}")

    def _validate_and_build_quiz(self, raw_json: dict, document_id: str, difficulty: DifficultyLevel, num_questions: int) -> Quiz:
        """
        Validate JSON structure and build a typed Quiz Pydantic object.
        Skips individual invalid questions rather than failing entirely.
        """
        if "questions" not in raw_json:
            raise ValueError("JSON missing 'questions' key")

        validated_questions = []

        for i, q_data in enumerate(raw_json["questions"]):
            try:
                q_type_str = q_data.get("type", "").lower()
                q_type = QuestionType(q_type_str) if q_type_str in [t.value for t in QuestionType] else QuestionType.PROMPT

                question_text = (q_data.get("question") or "").strip()
                correct_answer = (q_data.get("correct_answer") or "").strip()
                explanation = (q_data.get("explanation") or "").strip()

                if not question_text or not correct_answer:
                    raise ValueError("Empty question or answer")

                hint = q_data.get("hint")
                # Validate hint is present for radio/multiple_choice, null for fill_blank
                if q_type in [QuestionType.RADIO, QuestionType.MULTIPLE_CHOICE]:
                    hint = hint or None  # Should have been generated by LLM
                elif q_type == QuestionType.FILL_BLANK:
                    hint = None  # Explicitly null for fill_blank
                # PROMPT can have hint or not

                validated_questions.append(Question(
                    question_id=str(uuid.uuid4()),
                    type=q_type,
                    question=question_text,
                    options=q_data.get("options"),
                    correct_answer=correct_answer,
                    explanation=explanation or "No explanation provided.",
                    hint=(q_data.get("hint") if q_data.get("hint") else None),
                ))

            except Exception as e:
                logger.warning(f"Skipping invalid question {i+1}: {e}")

        if not validated_questions:
            raise ValueError("No valid questions in LLM output")
       
        quiz = Quiz(
            quiz_id=str(uuid.uuid4()),
            course_id=document_id,
            difficulty=difficulty,
            num_questions=len(validated_questions),
            questions=validated_questions,
        )

        logger.info(f"Quiz validated | {len(validated_questions)}/{num_questions} questions | quiz_id={quiz.quiz_id}")
        return quiz

    async def generate_quiz(
        self,
        document_id: str,
        difficulty: DifficultyLevel,
        num_questions: int,
        question_type: str | None = None,
        generation_memory: Optional[GenerationMemory] = None,
    ) -> Quiz:
        """
        Full RAG pipeline — retrieve → prompt → call API → validate → return quiz.
        Retries up to MAX_RETRY_ATTEMPTS times if output is invalid.
        
        Args:
            document_id: Course/document identifier
            difficulty: Difficulty level (easy|medium|hard)
            num_questions: Number of questions to generate
            question_type: Optional constraint on question type
            generation_memory: Optional session generation memory for diversity enforcement
        """
        logger.info(f"Generating quiz | doc={document_id} | diff={difficulty} | n={num_questions}")

        # Step 1: Retrieve relevant chunks
        query = self.retriever.build_retrieval_query(difficulty.value, num_questions)
        chunks = self.retriever.retrieve(document_id, query, settings.RETRIEVER_TOP_K)
        context_texts = [c.page_content for c in chunks]

        if not context_texts:
            raise ValueError(f"No content retrieved for document_id={document_id}")

        # Temporarily inject generation memory if provided
        original_memory = self.generation_memory
        if generation_memory is not None:
            self.generation_memory = generation_memory

        try:
            return await self._generate_from_context(document_id, difficulty, num_questions, question_type, context_texts)
        finally:
            self.generation_memory = original_memory

    async def generate_quiz_with_index_range(
        self,
        document_id: str,
        difficulty: DifficultyLevel,
        num_questions: int,
        question_type: str | None = None,
        generation_memory: Optional[GenerationMemory] = None,
        start_chunk: int = 0,
    ) -> Quiz:
        """Generate quiz using cyclic chunk retrieval (supports short documents)."""
        logger.info(
            f"Generating quiz via index range | doc={document_id} | "
            f"diff={difficulty} | n={num_questions} | start_offset={start_chunk}"
        )

        chunks = self.retriever.get_chunks_cyclic(document_id, start_offset=start_chunk, count=10)
        context_texts = [c.page_content for c in chunks]

        if not context_texts:
            raise ValueError(f"No chunks for document_id={document_id}")

        original_memory = self.generation_memory
        if generation_memory is not None:
            self.generation_memory = generation_memory

        try:
            return await self._generate_from_context(document_id, difficulty, num_questions, question_type, context_texts)
        finally:
            self.generation_memory = original_memory

    async def _generate_from_context(
        self,
        document_id: str,
        difficulty: DifficultyLevel,
        num_questions: int,
        question_type: str | None,
        context_texts: List[str],
    ) -> Quiz:
        """Internal method to generate from pre-retrieved context."""
        # Step 2: Generation loop with retry
        last_error = None
        for attempt in range(1, settings.MAX_RETRY_ATTEMPTS + 1):
            logger.info(f"Generation attempt {attempt}/{settings.MAX_RETRY_ATTEMPTS}")
            try:
                prompt = self._build_prompt(
                    context_texts,
                    difficulty.value,
                    num_questions,
                    question_type=question_type,
                    generation_memory=self.generation_memory,
                )
                raw_output = await self._call_hf_api(prompt)
                raw_json = self._extract_json(raw_output)
                quiz = self._validate_and_build_quiz(raw_json, document_id, difficulty, num_questions)
                logger.info(f"Quiz generation successful on attempt {attempt}")
                return quiz
            except Exception as e:
                last_error = e
                logger.warning(f"Attempt {attempt} failed: {e}")

        raise RuntimeError(f"Quiz generation failed after {settings.MAX_RETRY_ATTEMPTS} attempts. Last error: {last_error}")