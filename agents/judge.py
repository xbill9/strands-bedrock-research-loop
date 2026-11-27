"""Judge: same instruction and the same JudgeFeedback schema as the ADK judge."""

from typing import Literal

from pydantic import BaseModel, Field
from strands import Agent

from common import model, serve


class JudgeFeedback(BaseModel):
    """Structured feedback from the Judge agent."""

    status: Literal["pass", "fail"] = Field(
        description="Whether the research is sufficient ('pass') or needs more work ('fail')."
    )
    feedback: str = Field(
        description="Detailed feedback on what is missing or needs clarification if status is 'fail'. If 'pass', a brief confirmation."
    )


judge = Agent(
    name="judge",
    model=model(),
    description="Evaluates research findings for completeness and accuracy.",
    system_prompt="""
    You are a strict editor and fact-checker.
    Evaluate the 'research_findings' against the user's original request.
    Determine if the findings are sufficient to create a high-quality course.
    If they are good enough, output status='pass'.
    If they are missing key information, are too vague, or likely inaccurate, output status='fail' and provide specific, constructive 'feedback' on what to research next.
    """,
    structured_output_model=JudgeFeedback,
    callback_handler=None,
)

if __name__ == "__main__":
    serve(judge, 8002)
