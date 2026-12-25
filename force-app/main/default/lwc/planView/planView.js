import { LightningElement, api } from 'lwc';

// The AI plan is saved as plain text. Current plans use a fixed shape
// (see PlacementRecommendationService.parsePlan):
//   "1. Skill [High priority]\n   Action: ...\n   Resource: ..."    recommendation blocks
//   "Week 1: Goal\n   Topics: a, b\n   Practice: ...\n   Outcome: ..." roadmap blocks
// Plans written before that format use bullet lines instead:
//   "- Skill (Mandatory, Required: 80, Actual: 0): what to do"
//   "Week 1-2: goal" followed by bullet lines
// Both are turned into the same cards. Text in any other shape is shown as it is.
const PRIORITY_PILL = { high: 'pr-pill orange', medium: 'pr-pill sky', low: 'pr-pill lime' };
const WEEK_DOTS = ['dot green', 'dot sky', 'dot rose', 'dot amber'];
const BULLET = /^(?:[-*•]|\d+[.)])\s+/;

function clean(text) {
    return String(text || '')
        .replace(/\r/g, '')
        .replace(/\*\*/g, '')
        .replace(/`/g, '');
}

function lines(text) {
    return clean(text).split('\n').map((l) => l.trim()).filter(Boolean)
        // Section headings such as "RECOMMENDATIONS:" add nothing to the cards.
        .filter((l) => !/^[A-Z][A-Z &/-]+:?$/.test(l));
}

function blocks(text) {
    return clean(text)
        .split(/\n\s*\n/)
        .map((b) => b.split('\n').map((l) => l.trim()).filter(Boolean))
        .filter((ls) => ls.length);
}

// "Topics: a, b" -> { name: 'topics', value: 'a, b' }
function fieldOf(line) {
    const m = line.replace(BULLET, '').match(/^([A-Za-z ]{3,20}):\s*(.+)$/);
    return m ? { name: m[1].trim().toLowerCase(), value: m[2].trim() } : null;
}

function capital(word) {
    return word ? word.charAt(0).toUpperCase() + word.slice(1) : '';
}

function priorityOf(text) {
    const t = String(text || '').toLowerCase();
    if (/\bhigh\b|mandatory/.test(t)) {
        return 'high';
    }
    if (/\blow\b|optional/.test(t)) {
        return 'low';
    }
    return /\bmedium\b/.test(t) ? 'medium' : '';
}

function recItem(id, skill, priority, action) {
    return {
        key: id,
        skill,
        priority: priority ? capital(priority) + ' priority' : '',
        pillClass: PRIORITY_PILL[priority] || 'pr-pill',
        action
    };
}

export function parseRecommendations(text) {
    // Current format: one block per skill.
    const current = [];
    blocks(text).forEach((ls, i) => {
        const m = ls[0].match(/^(\d+)[.)]\s*(.+?)\s*(?:\[\s*(\w+)\s*priority\s*\])?$/i);
        if (!m || !ls.slice(1).some((l) => fieldOf(l))) {
            return;
        }
        const f = {};
        ls.slice(1).forEach((l) => {
            const field = fieldOf(l);
            if (field) {
                f[field.name] = field.value;
            }
        });
        current.push(recItem('r' + i, m[2], (m[3] || '').toLowerCase(), f.action));
    });
    if (current.length) {
        return current;
    }
    // Older format: one bullet line per skill, "Skill (details): what to do".
    const older = [];
    lines(text).forEach((l, i) => {
        if (!BULLET.test(l)) {
            if (older.length) {
                older[older.length - 1].action += ' ' + l; // wrapped text of the previous item
            }
            return;
        }
        const body = l.replace(BULLET, '');
        let m = body.match(/^(.{2,80}?)\s*\(([^)]*)\)\s*:\s*(.+)$/);
        if (m) {
            older.push(recItem('o' + i, m[1], priorityOf(m[2]), m[3]));
            return;
        }
        m = body.match(/^([^:]{2,60}):\s*(.+)$/);
        if (m) {
            older.push(recItem('o' + i, m[1], priorityOf(m[1]), m[2]));
        }
    });
    return older;
}

export function parseRoadmap(text) {
    const weeks = [];
    let current = null;
    lines(text).forEach((l) => {
        const m = l.replace(BULLET, '').match(/^Week\s*(\d+)(?:\s*(?:-|–|to)\s*(\d+))?\s*[:.–-]\s*(.*)$/i);
        if (m) {
            const i = weeks.length;
            current = {
                key: 'w' + i,
                num: m[1],
                label: m[2] ? `Weeks ${m[1]}–${m[2]}` : `Week ${m[1]}`,
                goal: m[3],
                dotClass: WEEK_DOTS[i % WEEK_DOTS.length],
                topics: [],
                notes: []
            };
            weeks.push(current);
            return;
        }
        if (!current) {
            return;
        }
        const field = fieldOf(l);
        const kind = field ? field.name : '';
        if (kind === 'topics') {
            current.topics = field.value.split(',').map((t) => t.trim().replace(/^and\s+/i, '')).filter(Boolean)
                .map((t, j) => ({ key: current.key + 't' + j, label: t }));
        } else if (kind === 'practice' || kind === 'outcome') {
            current[kind] = field.value;
        } else if (!current.goal) {
            current.goal = l.replace(BULLET, '');
        } else {
            current.notes.push({ key: current.key + 'n' + current.notes.length, text: l.replace(BULLET, '') });
        }
    });
    return weeks.map((w) => ({ ...w, hasTopics: w.topics.length > 0, hasNotes: w.notes.length > 0 }));
}

export default class PlanView extends LightningElement {
    @api recommendations;
    @api roadmap;
    // 'both' (default), 'rec' or 'road': the mentor screen shows each part in its own accordion section.
    @api section = 'both';

    get showRec() {
        return this.section !== 'road' && Boolean(this.recommendations);
    }

    get showRoad() {
        return this.section !== 'rec' && Boolean(this.roadmap);
    }

    get showHeadings() {
        return this.section === 'both';
    }

    get recItems() {
        return parseRecommendations(this.recommendations);
    }

    get recParsed() {
        return this.recItems.length > 0;
    }

    get weeks() {
        return parseRoadmap(this.roadmap);
    }

    get roadParsed() {
        return this.weeks.length > 0;
    }

    get roadTitle() {
        const w = this.weeks;
        if (!w.length) {
            return 'Learning roadmap';
        }
        const last = w[w.length - 1].label.match(/(\d+)$/);
        return (last ? last[1] : w.length) + '-week roadmap';
    }

    get recPlain() {
        return clean(this.recommendations);
    }

    get roadPlain() {
        return clean(this.roadmap);
    }
}
