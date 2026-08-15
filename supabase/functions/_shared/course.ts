import manifest from "./course-v1.json" with { type: "json" };

export type TrustedPhrase = {
  id: string;
  text: string;
  lessonID: string;
  lessonOrder: number;
  criticalFeature: string;
  coachingTip: string;
  isBoss: boolean;
  order: number;
};

type CourseManifest = {
  units: Array<{
    lessons: Array<{
      id: string;
      order: number;
      criticalFeature: string;
      tip: string;
      phrases: string[];
    }>;
  }>;
};

export const phrases = new Map<string, TrustedPhrase>();
export const lessonSequence: string[] = [];

for (const unit of (manifest as CourseManifest).units) {
  for (const lesson of unit.lessons) {
    lessonSequence.push(lesson.id);
    lesson.phrases.forEach((text, index) => {
      const id = `${lesson.id}-phrase-${index + 1}`;
      phrases.set(id, {
        id,
        text,
        lessonID: lesson.id,
        lessonOrder: lessonSequence.length,
        criticalFeature: lesson.criticalFeature,
        coachingTip: lesson.tip,
        isBoss: index === lesson.phrases.length - 1,
        order: index,
      });
    });
  }
}
